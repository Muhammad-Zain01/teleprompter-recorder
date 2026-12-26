import SwiftUI

/// One choice in a `ThemePicker`.
struct PickerOption<Value: Hashable>: Identifiable {
    let value: Value
    let label: String
    var id: Value { value }
}

/// K3: a drop-down used for devices and settings.
struct ThemePicker<Value: Hashable>: View {
    let title: String
    let options: [PickerOption<Value>]
    let selection: Value?
    var placeholder = "Choose…"
    /// Without it, the title is still read by VoiceOver.
    var showsTitle = true
    let onSelect: (Value) -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            if showsTitle {
                Text(title)
                    .font(Theme.TextStyle.caption)
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
            Menu {
                ForEach(options) { option in
                    Button {
                        onSelect(option.value)
                    } label: {
                        if option.value == selection {
                            Label(option.label, systemImage: "checkmark")
                        } else {
                            Text(option.label)
                        }
                    }
                }
            } label: {
                HStack(spacing: Theme.Spacing.s) {
                    Text(selectedLabel ?? placeholder)
                        .foregroundStyle(selectedLabel == nil ? Theme.Palette.warning : Theme.Palette.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down")
                        .foregroundStyle(Theme.Palette.textSecondary)
                }
                .font(Theme.TextStyle.body)
                .padding(.horizontal, Theme.Spacing.m)
                .frame(maxWidth: .infinity, minHeight: Theme.Control.height)
                .background(Theme.Palette.surface, in: RoundedRectangle(cornerRadius: Theme.Corner.medium))
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.Corner.medium)
                        .strokeBorder(Theme.Palette.border, lineWidth: Theme.Stroke.hairline)
                }
                .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .opacity(isEnabled ? 1 : Theme.Opacity.disabled)
            .accessibilityLabel(title)
            .accessibilityValue(selectedLabel ?? placeholder)
        }
    }

    private var selectedLabel: String? {
        options.first { $0.value == selection }?.label
    }
}

/// K3: the speed slider. Drag it, or focus it and use the left and right arrow keys.
struct SpeedSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let label: String

    @FocusState private var isFocused: Bool

    var body: some View {
        GeometryReader { proxy in
            let travel = max(proxy.size.width - Theme.Control.sliderKnob, 1)
            let fraction = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Theme.Palette.surfaceHover)
                    .frame(height: Theme.Control.sliderTrack)
                Capsule()
                    .fill(Theme.Palette.accent)
                    .frame(width: travel * fraction + Theme.Control.sliderKnob / 2, height: Theme.Control.sliderTrack)
                Circle()
                    .fill(Theme.Palette.knob)
                    .shadow(color: Theme.Shadow.color, radius: Theme.Stroke.focus)
                    .frame(width: Theme.Control.sliderKnob, height: Theme.Control.sliderKnob)
                    .overlay {
                        if isFocused {
                            Circle().stroke(Theme.Palette.accent, lineWidth: Theme.Stroke.focus)
                        }
                    }
                    .offset(x: travel * fraction)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let position = (drag.location.x - Theme.Control.sliderKnob / 2) / travel
                set(range.lowerBound + position * (range.upperBound - range.lowerBound))
            })
        }
        .frame(height: Theme.Control.iconSize)
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(.leftArrow) { set(value - step); return .handled }
        .onKeyPress(.rightArrow) { set(value + step); return .handled }
        .accessibilityRepresentation {
            Slider(value: $value, in: range, step: step) { Text(label) }
        }
    }

    private func set(_ newValue: Double) {
        let stepped = (newValue / step).rounded() * step
        value = min(max(stepped, range.lowerBound), range.upperBound)
    }
}

struct ThemeTextField: View {
    let placeholder: String
    @Binding var text: String

    @FocusState private var isFocused: Bool

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(Theme.TextStyle.body)
            .focused($isFocused)
            .padding(.horizontal, Theme.Spacing.m)
            .frame(minHeight: Theme.Control.height)
            .background(Theme.Palette.surface, in: RoundedRectangle(cornerRadius: Theme.Corner.medium))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Corner.medium)
                    .strokeBorder(
                        isFocused ? Theme.Palette.accent : Theme.Palette.border,
                        lineWidth: isFocused ? Theme.Stroke.focus : Theme.Stroke.hairline
                    )
            }
    }
}
