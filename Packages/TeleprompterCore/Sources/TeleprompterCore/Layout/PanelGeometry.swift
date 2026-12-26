import Foundation

/// C10: a panel's place on one screen, measured from that screen's top left corner.
/// This keeps it right even if you rearrange your screens.
public struct SavedPanelFrame: Codable, Equatable, Sendable {
    public var left: Double
    public var top: Double
    public var width: Double
    public var height: Double

    public init(_ frame: CGRect, on screen: CGRect) {
        left = frame.minX - screen.minX
        top = screen.maxY - frame.maxY
        width = frame.width
        height = frame.height
    }

    /// The screen position, pushed back inside the screen if it no longer fits.
    public func frame(on screen: CGRect) -> CGRect {
        let width = min(self.width, screen.width)
        let height = min(self.height, screen.height)
        let x = min(max(screen.minX + left, screen.minX), screen.maxX - width)
        let maxY = min(max(screen.maxY - top, screen.minY + height), screen.maxY)
        return CGRect(x: x, y: maxY - height, width: width, height: height)
    }
}

/// E7: where the picture and the framing guides sit inside a view. Guides never crop the file.
public enum FramingGeometry {
    /// The largest rectangle with this shape (width ÷ height) centred inside `area`.
    public static func fit(aspect: Double, in area: CGRect) -> CGRect {
        guard aspect > 0, area.width > 0, area.height > 0 else { return .zero }
        let width = min(area.width, area.height * aspect)
        let height = width / aspect
        return CGRect(x: area.midX - width / 2, y: area.midY - height / 2, width: width, height: height)
    }
}
