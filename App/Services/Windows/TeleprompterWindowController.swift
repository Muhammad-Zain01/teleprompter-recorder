import AppKit
import Observation
import SwiftUI
import TeleprompterCore

/// Creates the teleprompter panel and decides where it goes (C1–C11).
@Observable
final class TeleprompterWindowController {
    private(set) var isVisible = false
    private(set) var isClickThrough = false
    /// A short description of where the panel is.
    private(set) var placementSummary: String?
    /// Empty space at the top, because the notch covers it.
    private(set) var hiddenTopHeight: CGFloat = 0
    private(set) var notchWidth: CGFloat = 0
    /// Drives the open and close animation (K7).
    private(set) var isExpanded = false
    var isHovering = false
    var notice: String?

    /// Builds the SwiftUI content. Set once by `AppState`.
    @ObservationIgnored var makeContent: (() -> AnyView)?
    /// C9: the lock is only allowed when there is a working way to unlock.
    @ObservationIgnored var canUnlock: () -> Bool = { true }
    /// Called when you drag or resize the panel, for the "move together" lock (E4).
    @ObservationIgnored var onMove: (() -> Void)?
    /// A mouse wheel or trackpad over the panel. Positive moves further into the text.
    @ObservationIgnored var onScroll: ((CGFloat) -> Void)?

    @ObservationIgnored private(set) var panel: FloatingPanel?
    @ObservationIgnored private var isPlacing = false
    @ObservationIgnored private var resize: PanelResize?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private var hideTask: Task<Void, Never>?

    private let settings: SettingsModel

    private static let minimumSize = CGSize(width: 320, height: 130)
    private static let closeDuration = Duration.milliseconds(220)

    var isFreeMode: Bool { settings.value.prompter.isFreeMode }

    init(settings: SettingsModel) {
        self.settings = settings
        // C11: react when a screen is added, removed or changed.
        tasks.append(Task { [weak self] in
            let changes = NotificationCenter.default
                .notifications(named: NSApplication.didChangeScreenParametersNotification)
                .map { _ in () }
            for await _ in changes { self?.screensChanged() }
        })
    }

    // MARK: - Showing

    func toggleVisibility() {
        isVisible ? hide() : show()
    }

    func show() {
        hideTask?.cancel()
        if panel == nil { makePanel() }
        guard let panel else { return }
        isVisible = true
        place()
        panel.orderFrontRegardless()
        // Wait one turn, so the view starts small and animates open.
        Task { isExpanded = true }
    }

    func hide() {
        guard isVisible else { return }
        // Never leave a hidden panel locked.
        setClickThrough(false)
        isVisible = false
        isExpanded = false
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: Self.closeDuration)
            guard !Task.isCancelled else { return }
            self?.panel?.orderOut(nil)
        }
    }

    private func makePanel() {
        guard let makeContent else { return }
        let panel = FloatingPanel()
        panel.host(makeContent()) { [weak self] isHovering in
            self?.isHovering = isHovering
            if !isHovering { self?.setPointerOnControl(false) }
        } onScroll: { [weak self] distance in
            self?.onScroll?(distance)
        }
        tasks.append(Task { [weak self, weak panel] in
            let moves = NotificationCenter.default
                .notifications(named: NSWindow.didMoveNotification, object: panel).map { _ in () }
            for await _ in moves { self?.panelMoved() }
        })
        self.panel = panel
    }

    // MARK: - Modes and lock

    /// C1, C2
    func setFreeMode(_ isFree: Bool) {
        guard isFree != isFreeMode else { return }
        settings.value.prompter.isFreeMode = isFree
        place()
    }

    /// C4: also brings a lost panel back.
    func backToNotch() {
        settings.value.prompter.isFreeMode = false
        if isVisible { place() } else { show() }
    }

    /// C9
    func setClickThrough(_ isOn: Bool) {
        if isOn && !canUnlock() {
            notice = "Click-through was not locked, because the unlock shortcut is not working. "
                + "Set another one in Settings → Shortcuts."
            return
        }
        notice = nil
        isClickThrough = isOn
        panel?.ignoresMouseEvents = isOn
        if isOn { isHovering = false }
    }

    // MARK: - Placing

    func place() {
        guard let panel, let notchPlacement = notchPlacement() else { return }
        isPlacing = true
        defer { isPlacing = false }

        let screens = NSScreen.screens
        let frame: CGRect
        if isFreeMode {
            hiddenTopHeight = 0
            notchWidth = 0
            frame = freeFrame(near: notchPlacement)
        } else {
            let screen = screens[notchPlacement.screenIndex]
            hiddenTopHeight = notchPlacement.hiddenTopHeight
            notchWidth = ScreenMetrics(screen).notch?.width ?? 0
            frame = notchPlacement.frame
        }
        apply(frame, to: panel)
    }

    private func apply(_ frame: CGRect, to panel: FloatingPanel) {
        panel.isMovableByWindowBackground = isFreeMode
        refreshShadow()
        panel.ignoresMouseEvents = isClickThrough
        panel.setFrame(frame, display: true)
        updateSummary(frame)
    }

    /// Only a solid panel in free mode has a shadow.
    func refreshShadow() {
        panel?.hasShadow = isFreeMode && settings.value.prompter.backgroundOpacity > 0.9
    }

    /// While the mouse is on the scrollbar or a slider, a drag must not move the window.
    func setPointerOnControl(_ isOnControl: Bool) {
        panel?.isMovableByWindowBackground = isFreeMode && !isOnControl
    }

    private func notchPlacement() -> NotchPlacement? {
        let screens = NSScreen.screens
        let mainIndex = NSScreen.main.flatMap { screens.firstIndex(of: $0) } ?? 0
        let prompter = settings.value.prompter
        return NotchPlacement.place(
            contentSize: CGSize(width: prompter.notchWidth, height: prompter.notchHeight),
            screens: screens.map(ScreenMetrics.init), preferredIndex: mainIndex
        )
    }

    /// C10: the saved place on the last screen. C11: if that screen is gone, the top centre of
    /// a screen that is connected.
    private func freeFrame(near notch: NotchPlacement) -> CGRect {
        let screens = NSScreen.screens
        let frames = settings.value.prompterFrames
        let lastKey = settings.value.lastPrompterScreen

        if let lastKey, let saved = frames[lastKey],
           let screen = screens.first(where: { $0.stableKey == lastKey }) {
            return saved.frame(on: screen.frame)
        }
        let size = lastKey.flatMap { frames[$0] }.map { CGSize(width: $0.width, height: $0.height) }
            ?? CGSize(width: settings.value.prompter.notchWidth, height: settings.value.prompter.notchHeight)
        let screen = screens[notch.screenIndex]

        // A screen you used before, if one is connected.
        if lastKey != nil, let saved = frames[screen.stableKey] { return saved.frame(on: screen.frame) }

        let top = lastKey == nil ? notch.frame.maxY - Theme.Teleprompter.freeModeDrop : screen.visibleFrame.maxY
        return CGRect(
            x: screen.visibleFrame.midX - size.width / 2, y: top - size.height,
            width: size.width, height: size.height
        )
    }

    private func updateSummary(_ frame: CGRect) {
        let screenName = NSScreen.holding(frame)?.localizedName ?? "Off screen"
        let place = isFreeMode ? "free" : (hiddenTopHeight > 0 ? "under the notch" : "top centre, no notch")
        placementSummary = "\(screenName), \(place)"
        Log.windows.info("Teleprompter: \(screenName, privacy: .public) \(NSStringFromRect(frame), privacy: .public)")
    }

    private func panelMoved() {
        guard !isPlacing, isVisible, isFreeMode else { return }
        saveFreeFrame()
        onMove?()
    }

    private func saveFreeFrame() {
        guard let panel, let screen = NSScreen.holding(panel.frame) else { return }
        settings.value.prompterFrames[screen.stableKey] = SavedPanelFrame(panel.frame, on: screen.frame)
        settings.value.lastPrompterScreen = screen.stableKey
        updateSummary(panel.frame)
    }

    private func screensChanged() {
        guard isVisible else { return }
        // Both modes work this out again from what is connected now.
        place()
    }

    /// Used by the "move together" lock. It moves the panel without treating it as your drag.
    func move(to origin: CGPoint) {
        guard let panel, isVisible else { return }
        if !isFreeMode { detachFromNotch() }
        isPlacing = true
        panel.setFrameOrigin(origin)
        isPlacing = false
        saveFreeFrame()
    }

    /// Switches to free mode but leaves the panel where it is.
    private func detachFromNotch() {
        settings.value.prompter.isFreeMode = true
        hiddenTopHeight = 0
        notchWidth = 0
        panel?.isMovableByWindowBackground = true
    }

    // MARK: - Resizing (C5)

    /// Call on every change of the resize drag, then `endResize()`.
    func continueResize() {
        guard let panel else { return }
        if resize == nil { resize = PanelResize(frame: panel.frame) }
        guard let resize else { return }

        let start = resize.startFrame
        let movement = resize.movement
        // In notch mode the panel stays centred, so it grows on both sides.
        let widthChange = isFreeMode ? movement.width : movement.width * 2
        let width = max(start.width + widthChange, Self.minimumSize.width)
        let height = max(start.height + movement.height, Self.minimumSize.height + hiddenTopHeight)
        let x = isFreeMode ? start.minX : start.midX - width / 2

        isPlacing = true
        panel.setFrame(CGRect(x: x, y: start.maxY - height, width: width, height: height), display: true)
        isPlacing = false
    }

    func endResize() {
        guard let panel, resize != nil else { return }
        resize = nil
        if isFreeMode {
            saveFreeFrame()
            onMove?()
        } else {
            settings.value.prompter.notchWidth = panel.frame.width
            settings.value.prompter.notchHeight = panel.frame.height - hiddenTopHeight
            place()
        }
    }
}

extension ScreenMetrics {
    init(_ screen: NSScreen) {
        self.init(
            frame: screen.frame,
            visibleFrame: screen.visibleFrame,
            safeAreaTop: screen.safeAreaInsets.top,
            leftOfNotchWidth: screen.auxiliaryTopLeftArea?.width,
            rightOfNotchWidth: screen.auxiliaryTopRightArea?.width
        )
    }
}
