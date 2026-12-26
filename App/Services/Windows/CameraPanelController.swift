import AppKit
import Observation
import SwiftUI
import TeleprompterCore

/// The floating camera preview: drag it, resize it, choose its shape (E3, K6).
@Observable
final class CameraPanelController {
    private(set) var isVisible = false
    var isHovering = false

    @ObservationIgnored var makeContent: (() -> AnyView)?
    @ObservationIgnored var onMove: (() -> Void)?
    @ObservationIgnored private(set) var panel: FloatingPanel?
    @ObservationIgnored private var isPlacing = false
    @ObservationIgnored private var resize: PanelResize?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []

    private let settings: SettingsModel
    private let capture: any CaptureServicing

    private static let widths = 140.0...900.0

    init(settings: SettingsModel, capture: any CaptureServicing) {
        self.settings = settings
        self.capture = capture
        tasks.append(Task { [weak self] in
            let changes = NotificationCenter.default
                .notifications(named: NSApplication.didChangeScreenParametersNotification)
                .map { _ in () }
            for await _ in changes {
                if self?.isVisible == true { self?.place() }
            }
        })
    }

    var shape: PreviewShape { settings.value.previewShape }

    /// Width ÷ height. Circle and square previews are square.
    private var aspect: Double {
        guard shape == .rounded, capture.videoSize.height > 0 else { return 1 }
        return capture.videoSize.width / capture.videoSize.height
    }

    func toggleVisibility() {
        isVisible ? hide() : show()
    }

    func show() {
        if panel == nil { makePanel() }
        guard let panel else { return }
        isVisible = true
        place()
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        fade(panel, to: 1)
        Task {
            await capture.startPreview(for: .floatingPreview)
            // The camera's picture shape is only known once it runs.
            if isVisible { place() }
        }
    }

    func hide() {
        guard isVisible else { return }
        isVisible = false
        capture.stopPreview(for: .floatingPreview)
        guard let panel else { return }
        fade(panel, to: 0) { [weak self] in
            // Unless it was opened again during the fade.
            if self?.isVisible == false { panel.orderOut(nil) }
        }
    }

    private func fade(_ panel: FloatingPanel, to alpha: CGFloat, then: @escaping @MainActor () -> Void = {}) {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.alphaValue = alpha
            then()
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Theme.Motion.panelFade
            panel.animator().alphaValue = alpha
        } completionHandler: {
            MainActor.assumeIsolated { then() }
        }
    }

    func setShape(_ shape: PreviewShape) {
        settings.value.previewShape = shape
        if isVisible { place() }
    }

    private func makePanel() {
        guard let makeContent else { return }
        let panel = FloatingPanel()
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.host(makeContent()) { [weak self] isHovering in
            self?.isHovering = isHovering
        }
        tasks.append(Task { [weak self, weak panel] in
            let moves = NotificationCenter.default
                .notifications(named: NSWindow.didMoveNotification, object: panel).map { _ in () }
            for await _ in moves { self?.panelMoved() }
        })
        self.panel = panel
    }

    // MARK: - Placing (C10, C11)

    private func place() {
        guard let panel, !NSScreen.screens.isEmpty else { return }
        isPlacing = true
        defer { isPlacing = false }

        let screens = NSScreen.screens
        let lastKey = settings.value.lastPreviewScreen
        let saved = lastKey.flatMap { settings.value.previewFrames[$0] }
        let width = saved?.width ?? Theme.CameraPreview.width
        let size = CGSize(width: width, height: width / aspect)

        let frame: CGRect
        if var saved, let screen = screens.first(where: { $0.stableKey == lastKey }) {
            saved.height = size.height
            frame = saved.frame(on: screen.frame)
        } else {
            let area = (NSScreen.main ?? screens[0]).visibleFrame
            frame = CGRect(
                x: area.maxX - size.width - Theme.CameraPreview.margin,
                y: area.minY + Theme.CameraPreview.margin,
                width: size.width, height: size.height
            )
        }
        panel.setFrame(frame, display: true)
        panel.invalidateShadow()
    }

    private func panelMoved() {
        guard !isPlacing, isVisible else { return }
        saveFrame()
        onMove?()
    }

    private func saveFrame() {
        guard let panel, let screen = NSScreen.holding(panel.frame) else { return }
        settings.value.previewFrames[screen.stableKey] = SavedPanelFrame(panel.frame, on: screen.frame)
        settings.value.lastPreviewScreen = screen.stableKey
    }

    func move(to origin: CGPoint) {
        guard let panel, isVisible else { return }
        isPlacing = true
        panel.setFrameOrigin(origin)
        isPlacing = false
        saveFrame()
    }

    // MARK: - Resizing

    func continueResize() {
        guard let panel else { return }
        if resize == nil { resize = PanelResize(frame: panel.frame) }
        guard let resize else { return }
        let start = resize.startFrame
        let width = min(max(start.width + resize.movement.width, Self.widths.lowerBound), Self.widths.upperBound)
        let height = width / aspect
        isPlacing = true
        panel.setFrame(CGRect(x: start.minX, y: start.maxY - height, width: width, height: height), display: true)
        isPlacing = false
    }

    func endResize() {
        guard resize != nil else { return }
        resize = nil
        panel?.invalidateShadow()
        saveFrame()
        onMove?()
    }
}
