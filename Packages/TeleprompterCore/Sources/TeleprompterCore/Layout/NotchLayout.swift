import Foundation

/// The facts about one screen that the teleprompter needs. The app fills this from `NSScreen`.
/// Coordinates are macOS screen coordinates: `y` grows upwards.
public struct ScreenMetrics: Equatable, Sendable {
    public let frame: CGRect
    /// The area not covered by the menu bar or Dock.
    public let visibleFrame: CGRect
    public let safeAreaTop: CGFloat
    /// Width of the free area to the left and right of the notch. `nil` without a notch.
    public let leftOfNotchWidth: CGFloat?
    public let rightOfNotchWidth: CGFloat?

    public init(
        frame: CGRect, visibleFrame: CGRect, safeAreaTop: CGFloat,
        leftOfNotchWidth: CGFloat?, rightOfNotchWidth: CGFloat?
    ) {
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.safeAreaTop = safeAreaTop
        self.leftOfNotchWidth = leftOfNotchWidth
        self.rightOfNotchWidth = rightOfNotchWidth
    }

    /// The rectangle hidden behind the camera housing, if this screen has one.
    public var notch: CGRect? {
        guard safeAreaTop > 0, let left = leftOfNotchWidth, let right = rightOfNotchWidth else { return nil }
        let width = frame.width - left - right
        guard width > 0 else { return nil }
        return CGRect(x: frame.minX + left, y: frame.maxY - safeAreaTop, width: width, height: safeAreaTop)
    }
}

/// Where the teleprompter goes in notch mode.
public struct NotchPlacement: Equatable, Sendable {
    public let frame: CGRect
    /// Height at the top of the panel that must stay empty, because the notch covers part of it.
    public let hiddenTopHeight: CGFloat
    public let screenIndex: Int

    /// Picks a screen with a notch. Without one, it uses the top centre of the preferred screen (C11).
    /// `contentSize` is the size of the readable area below the notch.
    public static func place(
        contentSize: CGSize, screens: [ScreenMetrics], preferredIndex: Int = 0, sideMargin: CGFloat = 24
    ) -> NotchPlacement? {
        guard !screens.isEmpty else { return nil }

        if let index = screens.firstIndex(where: { $0.notch != nil }), let notch = screens[index].notch {
            let screen = screens[index]
            let width = min(max(contentSize.width, notch.width + sideMargin * 2), screen.frame.width)
            let height = min(contentSize.height + notch.height, screen.frame.height)
            let x = clamp(notch.midX - width / 2, screen.frame.minX, screen.frame.maxX - width)
            return NotchPlacement(
                frame: CGRect(x: x, y: screen.frame.maxY - height, width: width, height: height),
                hiddenTopHeight: notch.height,
                screenIndex: index
            )
        }

        let index = screens.indices.contains(preferredIndex) ? preferredIndex : 0
        let area = screens[index].visibleFrame
        let width = min(contentSize.width, area.width)
        let height = min(contentSize.height, area.height)
        return NotchPlacement(
            frame: CGRect(x: area.midX - width / 2, y: area.maxY - height, width: width, height: height),
            hiddenTopHeight: 0,
            screenIndex: index
        )
    }

    private static func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
        min(max(value, low), high)
    }
}
