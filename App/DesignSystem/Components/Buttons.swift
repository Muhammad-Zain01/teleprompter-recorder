import SwiftUI

/// The app's button looks. Use as `.buttonStyle(.theme(.primary))`.
struct ThemeButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, destructive, ghost }

    let kind: Kind

    func makeBody(configuration: Configuration) -> some View {
        StyledButton(kind: kind, configuration: configuration)
    }

    /// A separate view, because hover and disabled state must live in a view.
    private struct StyledButton: View {
        let kind: Kind
        let configuration: Configuration

        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovering = false

        var body: some View {
            configuration.label
                .font(Theme.TextStyle.bodyStrong)
                .lineLimit(1)
                .foregroundStyle(foreground)
                .padding(.horizontal, Theme.Spacing.m)
                .frame(minHeight: Theme.Control.height)
                .background(background, in: RoundedRectangle(cornerRadius: Theme.Corner.medium))
                .overlay {
                    // Filled buttons already stand out, so only the plain one needs an edge.
                    if kind == .secondary {
                        RoundedRectangle(cornerRadius: Theme.Corner.medium)
                            .strokeBorder(Theme.Palette.border, lineWidth: Theme.Stroke.hairline)
                    }
                }
                .brightness(isHovering && isEnabled && isFilled ? Theme.Opacity.hoverBrightness : 0)
                .opacity(isEnabled ? (configuration.isPressed ? Theme.Opacity.pressed : 1) : Theme.Opacity.disabled)
                .contentShape(Rectangle())
                .onHover { isHovering = $0 }
                .themeAnimation(Theme.Motion.quick, value: isHovering)
        }

        private var isFilled: Bool { kind == .primary || kind == .destructive }

        private var foreground: Color {
            switch kind {
            case .primary: Theme.Palette.onAccent
            case .destructive: Theme.Palette.onRecord
            case .secondary, .ghost: Theme.Palette.textPrimary
            }
        }

        private var background: Color {
            switch kind {
            case .primary: Theme.Palette.accent
            case .destructive: Theme.Palette.record
            case .secondary: isHovering ? Theme.Palette.surfaceRaised : Theme.Palette.surface
            case .ghost: isHovering ? Theme.Palette.surfaceHover : .clear
            }
        }
    }
}

extension ButtonStyle where Self == ThemeButtonStyle {
    static func theme(_ kind: ThemeButtonStyle.Kind) -> ThemeButtonStyle { ThemeButtonStyle(kind: kind) }
}

/// A square button with only an icon. `label` is read by VoiceOver and shown as a tooltip.
struct IconButton: View {
    let systemName: String
    let label: String
    var isOn = false
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(Theme.TextStyle.bodyStrong)
                .foregroundStyle(isOn ? Theme.Palette.accentInk : Theme.Palette.textPrimary)
                .frame(width: Theme.Control.iconSize, height: Theme.Control.iconSize)
                .background(background, in: RoundedRectangle(cornerRadius: Theme.Corner.small))
                .opacity(isEnabled ? 1 : Theme.Opacity.disabled)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var background: Color {
        if isOn { return Theme.Palette.accentSoft }
        return isHovering ? Theme.Palette.surfaceHover : Theme.Palette.surfaceRaised
    }
}

/// An icon that opens a menu of less common actions.
struct IconMenu<Content: View>: View {
    var systemName = "ellipsis"
    let label: String
    @ViewBuilder let content: Content

    @State private var isHovering = false

    var body: some View {
        Menu {
            content
        } label: {
            Image(systemName: systemName)
                .font(Theme.TextStyle.bodyStrong)
                .foregroundStyle(Theme.Palette.textPrimary)
                .frame(width: Theme.Control.iconSize, height: Theme.Control.iconSize)
                .background(
                    isHovering ? Theme.Palette.surfaceHover : Theme.Palette.surfaceRaised,
                    in: RoundedRectangle(cornerRadius: Theme.Corner.small)
                )
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { isHovering = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}

/// A round button with an icon, and a word under it where there is room.
struct RoundButton: View {
    enum Kind { case plain, primary }

    let systemName: String
    /// Read by VoiceOver and shown as a tooltip.
    let label: String
    var caption: String?
    var kind = Kind.plain
    var isOn = false
    var size = Theme.Control.dockButton
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: Theme.Spacing.xs) {
                Image(systemName: systemName)
                    .font(Theme.TextStyle.roundIcon)
                    .foregroundStyle(foreground)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: size, height: size)
                    .background(background, in: Circle())
                if let caption {
                    Text(caption)
                        .font(Theme.TextStyle.caption)
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .lineLimit(1)
                        .frame(width: Theme.Control.transportCaption)
                }
            }
            .opacity(isEnabled ? 1 : Theme.Opacity.disabled)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .themeAnimation(Theme.Motion.quick, value: systemName)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var foreground: Color {
        if kind == .primary { return Theme.Palette.onAccent }
        return isOn ? Theme.Palette.accentInk : Theme.Palette.textPrimary
    }

    private var background: Color {
        if kind == .primary { return Theme.Palette.accent }
        if isOn { return Theme.Palette.accentSoft }
        return isHovering && isEnabled ? Theme.Palette.surfaceHover : Theme.Palette.surfaceRaised
    }
}

/// K3: the main record button. It starts a take, and stops the one that is running.
struct RecordButton: View {
    let isRecording: Bool
    /// Read by VoiceOver and shown as a tooltip.
    let label: String
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .strokeBorder(Theme.Palette.textPrimary, lineWidth: Theme.Stroke.recordRing)
                RoundedRectangle(cornerRadius: isRecording ? Theme.Corner.small : Theme.Control.recordDot / 2)
                    .fill(Theme.Palette.record)
                    .frame(width: dotSize, height: dotSize)
            }
            .frame(width: Theme.Control.recordSize, height: Theme.Control.recordSize)
            .contentShape(Circle())
            .opacity(isEnabled ? 1 : Theme.Opacity.disabled)
        }
        .buttonStyle(.plain)
        .themeAnimation(value: isRecording)
        .accessibilityLabel(label)
        .help(label)
    }

    private var dotSize: CGFloat {
        isRecording ? Theme.Control.recordStop : Theme.Control.recordDot
    }
}
