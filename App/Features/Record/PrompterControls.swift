import SwiftUI
import TeleprompterCore

/// Shows the teleprompter and says where it goes (C1–C4, C9).
struct PrompterWindowControls: View {
    let app: AppState

    private var windows: TeleprompterWindowController { app.teleprompter }

    var body: some View {
        Panel(title: "Teleprompter") {
            ThemeSwitch(title: "Show", isOn: windows.isVisible) { isOn in
                isOn ? windows.show() : windows.hide()
            }
            SegmentedTabs(
                options: [PickerOption(value: false, label: "At the notch"), PickerOption(value: true, label: "Anywhere")],
                selection: windows.isFreeMode
            ) { windows.setFreeMode($0) }
            ThemeSwitch(title: "Let clicks pass through", isOn: windows.isClickThrough) {
                windows.setClickThrough($0)
            }
            .disabled(!windows.isVisible)

            if windows.isClickThrough {
                Text("Clicks pass through the panel. Unlock with "
                    + "\(app.shortcutLabel(.toggleClickThrough)), here, or from the menu bar icon.")
                    .font(Theme.TextStyle.caption)
                    .foregroundStyle(Theme.Palette.warning)
            }
            if let notice = windows.notice {
                Banner(text: notice) { windows.notice = nil }
            }
        }
    }
}

/// "Moves in 2", while the first line stays still.
struct PrompterWaitLabel: View {
    let seconds: Int

    var body: some View {
        Label("Moves in \(seconds)", systemImage: "timer")
            .font(Theme.TextStyle.caption.monospacedDigit())
            .foregroundStyle(Theme.Palette.accentInk)
            .fixedSize()
    }
}

/// Text movement and appearance (C7, C8, D2–D5). Used on the Record screen and in Settings.
struct PrompterTextControls: View {
    let app: AppState

    private var look: PrompterSettings { app.settings.value.prompter }
    private var prompter: PrompterController { app.prompter }

    var body: some View {
        Panel(title: "Movement") {
            SegmentedTabs(
                options: [
                    PickerOption(value: ScrollMode.still, label: "Still bullets"),
                    PickerOption(value: ScrollMode.moving, label: "Moving text")
                ],
                selection: look.scrollMode
            ) { prompter.setMode($0) }

            HStack(spacing: Theme.Spacing.s) {
                if look.scrollMode == .moving {
                    RoundButton(
                        systemName: prompter.isPlaying ? "pause.fill" : "play.fill",
                        label: prompter.isPlaying ? "Pause text" : "Play text", kind: .primary
                    ) { prompter.togglePlay() }
                }
                RoundButton(systemName: "backward.end.fill", label: "Back to the top") { prompter.restart() }
                RoundButton(systemName: "chevron.up", label: "Previous bullet") { prompter.move(by: -1) }
                RoundButton(systemName: "chevron.down", label: "Next bullet") { prompter.move(by: 1) }
                Spacer(minLength: 0)
                if let seconds = prompter.secondsUntilMoving { PrompterWaitLabel(seconds: seconds) }
            }

            if look.scrollMode == .moving {
                LabeledSlider(
                    title: "Speed", valueText: "\(Int(look.speed))",
                    value: Binding(get: { prompter.speed }, set: { prompter.setSpeed($0) }),
                    range: PrompterSettings.speeds, step: PrompterSettings.speedStep
                )
                LabeledSlider(
                    title: "Wait before moving", valueText: look.startDelay == 0
                        ? "Off" : "\(look.startDelay.formatted()) s",
                    value: Binding(get: { look.startDelay }, set: { prompter.setStartDelay($0) }),
                    range: PrompterSettings.startDelays, step: PrompterSettings.startDelayStep
                )
                Text("Gives you time to read the first line.")
                    .font(Theme.TextStyle.caption)
                    .foregroundStyle(Theme.Palette.textSecondary)
                ThemeSwitch(title: "Start with the recording", isOn: look.startsAfterCountdown) {
                    app.settings.value.prompter.startsAfterCountdown = $0
                }
            }
        }
        Panel(title: "Appearance") {
            LabeledSlider(
                title: "Text size", valueText: "\(Int(look.textSize))",
                value: binding(\.textSize), range: PrompterSettings.textSizes, step: 1
            )
            LabeledSlider(
                title: "Line spacing", valueText: "\(Int(look.lineSpacing))",
                value: binding(\.lineSpacing), range: PrompterSettings.lineSpacings, step: 1
            )
            LabeledSlider(
                title: "Background", valueText: "\(Int(look.backgroundOpacity * 100))%",
                value: binding(\.backgroundOpacity), range: 0...1, step: 0.05
            )
            HStack(spacing: Theme.Spacing.s) {
                Text("Text color")
                    .font(Theme.TextStyle.caption)
                    .foregroundStyle(Theme.Palette.textSecondary)
                Spacer()
                ForEach(PrompterColor.allCases, id: \.self) { color in
                    Button {
                        app.settings.value.prompter.textColor = color
                    } label: {
                        Circle()
                            .fill(Theme.Palette.prompter(color))
                            .frame(width: Theme.Control.colorSwatch, height: Theme.Control.colorSwatch)
                            .overlay {
                                if look.textColor == color {
                                    Circle().stroke(Theme.Palette.accent, lineWidth: Theme.Stroke.focus)
                                        .padding(-Theme.Spacing.xs)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(color.rawValue.capitalized) text")
                    .accessibilityAddTraits(look.textColor == color ? .isSelected : [])
                }
            }
        }
    }

    private func binding(_ keyPath: WritableKeyPath<PrompterSettings, Double>) -> Binding<Double> {
        Binding(
            get: { app.settings.value.prompter[keyPath: keyPath] },
            set: { app.settings.value.prompter[keyPath: keyPath] = $0 }
        )
    }
}

/// Shows and hides the teleprompter and the floating camera.
struct FloatingWindowButtons: View {
    let app: AppState

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            RoundButton(
                systemName: "text.viewfinder",
                label: app.teleprompter.isVisible ? "Hide the teleprompter" : "Show the teleprompter",
                isOn: app.teleprompter.isVisible
            ) { app.teleprompter.toggleVisibility() }
            RoundButton(
                systemName: "person.crop.square",
                label: app.cameraPanel.isVisible ? "Hide the floating camera" : "Show the floating camera",
                isOn: app.cameraPanel.isVisible
            ) { app.cameraPanel.toggleVisibility() }
        }
    }
}
