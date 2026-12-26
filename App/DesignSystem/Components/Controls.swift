import SwiftUI

/// A row of tabs.
struct SegmentedTabs<Value: Hashable>: View {
    let options: [PickerOption<Value>]
    let selection: Value
    let onSelect: (Value) -> Void

    var body: some View {
        HStack(spacing: Theme.Spacing.xxs) {
            ForEach(options) { option in
                Button {
                    onSelect(option.value)
                } label: {
                    Text(option.label)
                        .font(Theme.TextStyle.bodyStrong)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: Theme.Control.iconSize)
                        .foregroundStyle(
                            option.value == selection ? Theme.Palette.textPrimary : Theme.Palette.textSecondary
                        )
                        .background {
                            if option.value == selection {
                                RoundedRectangle(cornerRadius: Theme.Corner.small)
                                    .fill(Theme.Palette.surface)
                                    .shadow(color: Theme.Shadow.card, radius: Theme.Stroke.focus, y: Theme.Stroke.hairline)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(option.value == selection ? .isSelected : [])
            }
        }
        .padding(Theme.Spacing.xxs)
        .background(Theme.Palette.surfaceRaised, in: RoundedRectangle(cornerRadius: Theme.Corner.medium))
        .themeAnimation(Theme.Motion.quick, value: selection)
    }
}

/// An on/off switch with its label.
struct ThemeSwitch: View {
    let title: String
    let isOn: Bool
    let onChange: (Bool) -> Void

    var body: some View {
        Toggle(isOn: Binding(get: { isOn }, set: { onChange($0) })) {
            Text(title)
                .font(Theme.TextStyle.body)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .tint(Theme.Palette.accent)
    }
}

/// A slider with its name and current value above it.
struct LabeledSlider: View {
    let title: String
    let valueText: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            HStack {
                Text(title).foregroundStyle(Theme.Palette.textSecondary)
                Spacer()
                Text(valueText).monospacedDigit()
            }
            .font(Theme.TextStyle.caption)
            SpeedSlider(value: $value, range: range, step: step, label: title)
        }
    }
}

/// F2: how loud the microphone is. The thin line shows the latest peak.
struct LevelMeter: View {
    let average: Double
    let peak: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.Palette.surfaceHover)
                Capsule()
                    .fill(color)
                    .frame(width: proxy.size.width * average)
                Rectangle()
                    .fill(Theme.Palette.textPrimary)
                    .frame(width: Theme.Control.meterMarker)
                    .offset(x: max(proxy.size.width * peak - Theme.Control.meterMarker, 0))
            }
        }
        .frame(height: Theme.Control.meterHeight)
        .clipShape(Capsule())
        .accessibilityElement()
        .accessibilityLabel("Microphone level")
        .accessibilityValue("\(Int(average * 100)) percent")
    }

    private var color: Color {
        if peak > 0.98 { return Theme.Palette.record }
        return peak > 0.9 ? Theme.Palette.warning : Theme.Palette.success
    }
}

/// A message across the top of a screen.
struct Banner: View {
    enum Kind { case warning, info, success }

    var kind = Kind.warning
    let text: String
    var onDismiss: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.s) {
            Image(systemName: icon).foregroundStyle(color)
            Text(text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            if let onDismiss {
                IconButton(systemName: "xmark", label: "Dismiss", action: onDismiss)
            }
        }
        .font(Theme.TextStyle.body)
        .padding(Theme.Spacing.m)
        .background(color.opacity(Theme.Opacity.tint), in: RoundedRectangle(cornerRadius: Theme.Corner.medium))
    }

    private var color: Color {
        switch kind {
        case .warning: Theme.Palette.warning
        case .info: Theme.Palette.accentInk
        case .success: Theme.Palette.success
        }
    }

    private var icon: String {
        switch kind {
        case .warning: "exclamationmark.triangle.fill"
        case .info: "info.circle.fill"
        case .success: "checkmark.circle.fill"
        }
    }
}

/// A corner handle for resizing a floating panel.
struct ResizeGrip: View {
    let onChange: () -> Void
    let onEnd: () -> Void

    var body: some View {
        Image(systemName: "arrow.up.left.and.arrow.down.right")
            .font(Theme.TextStyle.caption)
            .foregroundStyle(Theme.Palette.textPrimary)
            .frame(width: Theme.Control.resizeGrip, height: Theme.Control.resizeGrip)
            .background(Theme.Palette.surfaceRaised, in: RoundedRectangle(cornerRadius: Theme.Corner.small))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { _ in onChange() }
                    .onEnded { _ in onEnd() }
            )
            .help("Drag to resize")
            .accessibilityLabel("Resize")
    }
}

/// A multi-line text box.
struct ThemeTextEditor: View {
    @Binding var text: String
    var placeholder = ""
    var label = "Text"

    var body: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: $text)
                .font(Theme.TextStyle.editor)
                .lineSpacing(Theme.Spacing.xs)
                .scrollContentBackground(.hidden)
                .accessibilityLabel(label)
            if text.isEmpty {
                Text(placeholder)
                    .font(Theme.TextStyle.editor)
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .padding(.horizontal, Theme.Spacing.xs)
                    .allowsHitTesting(false)
            }
        }
        .padding(Theme.Spacing.s)
        .background(Theme.Palette.surface, in: RoundedRectangle(cornerRadius: Theme.Corner.medium))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Corner.medium)
                .strokeBorder(Theme.Palette.border, lineWidth: Theme.Stroke.hairline)
        }
    }
}

/// The frame every pop-up sheet uses.
struct SheetFrame<Content: View, Buttons: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @ViewBuilder let buttons: Buttons

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            Text(title).font(Theme.TextStyle.title)
            content
            HStack(spacing: Theme.Spacing.s) {
                Spacer()
                buttons
            }
        }
        .padding(Theme.Spacing.xl)
        .frame(width: Theme.Layout.sheetWidth)
        .foregroundStyle(Theme.Palette.textPrimary)
        .background(Theme.Palette.background)
        .preferredColorScheme(.light)
    }
}
