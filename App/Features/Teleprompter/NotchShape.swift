import SwiftUI

/// K4: a panel that looks like it grows out of the notch. The top edge is flat against the
/// screen edge, the top corners curve inwards, and the bottom corners are rounded.
struct NotchShape: Shape {
    var flare: CGFloat
    var corner: CGFloat

    func path(in rect: CGRect) -> Path {
        let flare = min(flare, rect.width / 4, rect.height / 2)
        let corner = min(corner, (rect.width - flare * 2) / 2, rect.height - flare)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + flare, y: rect.minY + flare),
            control: CGPoint(x: rect.minX + flare, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.minX + flare, y: rect.maxY - corner))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + flare + corner, y: rect.maxY),
            control: CGPoint(x: rect.minX + flare, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - flare - corner, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - flare, y: rect.maxY - corner),
            control: CGPoint(x: rect.maxX - flare, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - flare, y: rect.minY + flare))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.maxX - flare, y: rect.minY)
        )
        path.closeSubpath()
        return path
    }
}
