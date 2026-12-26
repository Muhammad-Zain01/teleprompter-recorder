import AppKit
import SwiftUI

/// A floating window without a title bar (K5). It stays above other apps without taking
/// their keyboard focus. Used by the teleprompter and the camera preview.
final class FloatingPanel: NSPanel {
    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        // Above the menu bar, so the panel can touch the notch. Set after `isFloatingPanel`.
        level = .statusBar
        // C6: every desktop, and over full-screen apps.
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        // Overlays stay dark, while the main window is light.
        appearance = NSAppearance(named: .darkAqua)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// macOS normally keeps windows below the menu bar. Notch mode needs the very top.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    /// Fills the panel with a SwiftUI view whose size the controller decides.
    func host(
        _ view: AnyView, onHoverChange: @escaping (Bool) -> Void,
        onScroll: ((CGFloat) -> Void)? = nil
    ) {
        let host = FloatingHostingView(rootView: view)
        host.sizingOptions = []
        host.safeAreaRegions = []
        host.onHoverChange = onHoverChange
        host.onScroll = onScroll
        contentView = host
    }
}

/// Lets the first click work, and notices the mouse even when another app is in front.
final class FloatingHostingView<Content: View>: NSHostingView<Content> {
    var onHoverChange: ((Bool) -> Void)?
    var onScroll: ((CGFloat) -> Void)?
    private var hoverArea: NSTrackingArea?

    /// A mouse wheel reports whole lines. A trackpad already reports points.
    private static var pointsPerWheelLine: CGFloat { 16 }

    override func scrollWheel(with event: NSEvent) {
        guard let onScroll else { return super.scrollWheel(with: event) }
        let scale = event.hasPreciseScrollingDeltas ? 1 : Self.pointsPerWheelLine
        onScroll(-event.scrollingDeltaY * scale)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        )
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onHoverChange?(true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onHoverChange?(false)
    }
}

extension NSScreen {
    /// A name for this screen that stays the same after unplugging and restarting (C10).
    var stableKey: String {
        let numberKey = NSDeviceDescriptionKey("NSScreenNumber")
        guard let number = deviceDescription[numberKey] as? CGDirectDisplayID,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue(),
              let text = CFUUIDCreateString(nil, uuid)
        else { return localizedName }
        return text as String
    }

    /// The screen holding most of this rectangle.
    static func holding(_ frame: CGRect) -> NSScreen? {
        func area(_ screen: NSScreen) -> CGFloat {
            let overlap = screen.frame.intersection(frame)
            return overlap.isNull ? 0 : overlap.width * overlap.height
        }
        return screens.filter { area($0) > 0 }.max { area($0) < area($1) }
    }
}

/// Tracks one resize drag, using the real mouse position so the panel can't "run away".
struct PanelResize {
    let startFrame: CGRect
    private let startMouse: CGPoint

    init(frame: CGRect) {
        startFrame = frame
        startMouse = NSEvent.mouseLocation
    }

    /// How far the mouse has moved: right is positive, down is positive.
    var movement: CGSize {
        let mouse = NSEvent.mouseLocation
        return CGSize(width: mouse.x - startMouse.x, height: startMouse.y - mouse.y)
    }
}
