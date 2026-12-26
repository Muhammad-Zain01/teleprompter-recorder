import SwiftUI

/// A titled box that groups related controls.
struct Panel<Content: View>: View {
    var title: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            if let title {
                Text(title)
                    .font(Theme.TextStyle.heading)
                    .foregroundStyle(Theme.Palette.textPrimary)
            }
            content
        }
        .padding(Theme.Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground(corner: Theme.Corner.large)
    }
}

extension View {
    /// A white card with a hairline edge and a soft lift.
    func cardBackground(corner: CGFloat = Theme.Corner.medium, border: Color = Theme.Palette.border) -> some View {
        background {
            RoundedRectangle(cornerRadius: corner)
                .fill(Theme.Palette.surface)
                .shadow(color: Theme.Shadow.card, radius: Theme.Shadow.cardRadius, y: Theme.Shadow.cardY)
        }
        .overlay {
            RoundedRectangle(cornerRadius: corner).strokeBorder(border, lineWidth: Theme.Stroke.hairline)
        }
    }
}

/// A selectable row, used for the sidebar and lists.
struct ListRow<Trailing: View>: View {
    var systemImage: String?
    let title: String
    var subtitle: String?
    var isSelected = false
    let action: () -> Void
    @ViewBuilder let trailing: Trailing

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Button(action: action) {
                HStack(spacing: Theme.Spacing.s) {
                    if let systemImage {
                        Image(systemName: systemImage)
                            .foregroundStyle(isSelected ? Theme.Palette.accentInk : Theme.Palette.textSecondary)
                            .frame(width: Theme.Spacing.l)
                    }
                    VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                        Text(title)
                            .font(Theme.TextStyle.bodyStrong)
                            .foregroundStyle(Theme.Palette.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if let subtitle {
                            Text(subtitle)
                                .font(Theme.TextStyle.caption)
                                .foregroundStyle(Theme.Palette.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            trailing
        }
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, Theme.Spacing.s)
        .background(background, in: RoundedRectangle(cornerRadius: Theme.Corner.medium))
        .onHover { isHovering = $0 }
    }

    private var background: Color {
        if isSelected { return Theme.Palette.accentSoft }
        return isHovering ? Theme.Palette.surfaceHover : .clear
    }
}

extension ListRow where Trailing == EmptyView {
    init(
        systemImage: String? = nil, title: String, subtitle: String? = nil,
        isSelected: Bool = false, action: @escaping () -> Void
    ) {
        self.init(
            systemImage: systemImage, title: title, subtitle: subtitle,
            isSelected: isSelected, action: action
        ) { EmptyView() }
    }
}

/// A short colored label for a state. The text carries the meaning, not only the color.
struct StatusBadge: View {
    enum Kind {
        case recording, paused

        var label: String {
            switch self {
            case .recording: "Recording"
            case .paused: "Paused"
            }
        }

        var color: Color {
            switch self {
            case .recording: Theme.Palette.record
            case .paused: Theme.Palette.warning
            }
        }
    }

    let kind: Kind

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            Circle()
                .fill(kind.color)
                .frame(width: Theme.Control.statusDot, height: Theme.Control.statusDot)
            Text(kind.label)
                .font(Theme.TextStyle.caption)
                .foregroundStyle(Theme.Palette.textPrimary)
        }
        .padding(.horizontal, Theme.Spacing.s)
        .padding(.vertical, Theme.Spacing.xs)
        .background(kind.color.opacity(Theme.Opacity.tint), in: Capsule())
    }
}

/// What a screen shows when it has nothing yet.
struct EmptyState<Actions: View>: View {
    let systemImage: String
    let title: String
    let message: String
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: Theme.Spacing.m) {
            Image(systemName: systemImage)
                .font(Theme.TextStyle.title)
                .foregroundStyle(Theme.Palette.textTertiary)
            Text(title)
                .font(Theme.TextStyle.heading)
                .foregroundStyle(Theme.Palette.textPrimary)
            Text(message)
                .font(Theme.TextStyle.body)
                .foregroundStyle(Theme.Palette.textSecondary)
                .multilineTextAlignment(.center)
            actions
        }
        .frame(maxWidth: Theme.Layout.emptyStateWidth)
        .padding(Theme.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension EmptyState where Actions == EmptyView {
    init(systemImage: String, title: String, message: String) {
        self.init(systemImage: systemImage, title: title, message: message) { EmptyView() }
    }
}

extension View {
    /// K7: animates a change, or applies it at once when "Reduce Motion" is on.
    func themeAnimation<Value: Equatable>(
        _ animation: Animation = Theme.Motion.standard, value: Value
    ) -> some View {
        modifier(ThemeAnimation(animation: animation, value: value))
    }
}

private struct ThemeAnimation<Value: Equatable>: ViewModifier {
    let animation: Animation
    let value: Value

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}

/// Cards in as many columns as fit, each at least `minimumWidth` wide.
/// Cards in one row share the same height.
struct CardGrid: Layout {
    var minimumWidth: CGFloat
    var spacing: CGFloat

    private func columns(for width: CGFloat) -> Int {
        let fitting = (width + spacing) / (minimumWidth + spacing)
        return fitting.isFinite ? max(1, Int(fitting)) : 1
    }

    /// SwiftUI may offer no width, or an endless one, while it measures.
    private func usableWidth(_ proposed: CGFloat?) -> CGFloat {
        guard let proposed, proposed.isFinite else { return minimumWidth }
        return proposed
    }

    private func rows(_ subviews: Subviews, width: CGFloat) -> (itemWidth: CGFloat, heights: [CGFloat], columns: Int) {
        let count = columns(for: width)
        let itemWidth = (width - spacing * CGFloat(count - 1)) / CGFloat(count)
        let heights = stride(from: 0, to: subviews.count, by: count).map { start in
            subviews[start..<min(start + count, subviews.count)]
                .map { $0.sizeThatFits(ProposedViewSize(width: itemWidth, height: nil)).height }
                .max() ?? 0
        }
        return (itemWidth, heights, count)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = usableWidth(proposal.width)
        let heights = rows(subviews, width: width).heights
        return CGSize(width: width, height: heights.reduce(0, +) + spacing * CGFloat(max(heights.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (itemWidth, heights, count) = rows(subviews, width: bounds.width)
        var y = bounds.minY
        for (row, height) in heights.enumerated() {
            for column in 0..<count {
                let index = row * count + column
                guard index < subviews.count else { break }
                subviews[index].place(
                    at: CGPoint(x: bounds.minX + CGFloat(column) * (itemWidth + spacing), y: y),
                    proposal: ProposedViewSize(width: itemWidth, height: height)
                )
            }
            y += height + spacing
        }
    }
}
