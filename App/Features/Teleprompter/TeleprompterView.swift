import SwiftUI
import TeleprompterCore

/// The floating text panel (C, D). In notch mode it looks like part of the notch (K4).
struct TeleprompterView: View {
    let app: AppState

    private var windows: TeleprompterWindowController { app.teleprompter }
    private var prompter: PrompterController { app.prompter }
    private var look: PrompterSettings { app.settings.value.prompter }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isNotchStyle: Bool { !windows.isFreeMode && windows.hiddenTopHeight > 0 }

    var body: some View {
        ZStack {
            background
            VStack(spacing: 0) {
                // Nothing is drawn here: the physical notch covers part of this strip.
                Color.clear.frame(height: windows.hiddenTopHeight)
                text
                    // In the side margin, so it never covers the words.
                    .overlay(alignment: .trailing) {
                        if prompter.scrollLimit > 0 {
                            PrompterScrollbar(prompter: prompter, isActive: windows.isHovering)
                                .onHover { windows.setPointerOnControl($0) }
                                .offset(x: Theme.Teleprompter.scrollbarWidth)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if windows.isHovering { sliders }
                    }
                    .padding(.top, Theme.Spacing.s)
                // K8: the controls keep their space, so the text never jumps.
                controls
                    .frame(height: Theme.Teleprompter.controlsHeight)
                    .padding(.bottom, Theme.Spacing.s)
            }
            .padding(.horizontal, Theme.Spacing.xl)
        }
        .overlay(alignment: .bottomTrailing) {
            if windows.isHovering {
                ResizeGrip(onChange: windows.continueResize, onEnd: windows.endResize)
                    .padding(Theme.Spacing.xs)
                    .padding(.trailing, isNotchStyle ? Theme.Teleprompter.flare : 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .scaleEffect(
            x: windows.isExpanded || reduceMotion ? 1 : Theme.Teleprompter.closedScale.width,
            y: windows.isExpanded || reduceMotion ? 1 : Theme.Teleprompter.closedScale.height,
            anchor: .top
        )
        .opacity(windows.isExpanded ? 1 : 0)
        .themeAnimation(Theme.Motion.panel, value: windows.isExpanded)
        .themeAnimation(value: windows.isHovering)
        .onChange(of: look.backgroundOpacity) { windows.refreshShadow() }
        .preferredColorScheme(.dark)
    }

    // MARK: - Background (C7)

    @ViewBuilder private var background: some View {
        let fill = Theme.Palette.stage.opacity(
            max(look.backgroundOpacity, Theme.Opacity.prompterMinimumBackground)
        )
        Group {
            if isNotchStyle {
                NotchShape(flare: Theme.Teleprompter.flare, corner: Theme.Corner.prompter).fill(fill)
            } else {
                RoundedRectangle(cornerRadius: Theme.Corner.prompter).fill(fill)
            }
        }
        .contentShape(Rectangle())
        // C2: drag it anywhere in free mode.
        .gesture(WindowDragGesture(), isEnabled: windows.isFreeMode)
        .allowsWindowActivationEvents(true)
    }

    // MARK: - Text

    private var text: some View {
        // The overlay lets the text be taller than the panel without stretching it.
        Color.clear
            .overlay(alignment: .top) {
                VStack(spacing: look.lineSpacing) {
                    ForEach(Array(prompter.lines.enumerated()), id: \.offset) { index, line in
                        bullet(line, index: index)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .coordinateSpace(.named("prompter"))
                .onGeometryChange(for: Double.self) { $0.size.height } action: { height in
                    prompter.setHeights(text: height)
                }
                .offset(y: -prompter.textOffset)
                // Only button jumps are animated. Your scrolling and moving text are not.
                .themeAnimation(value: prompter.jumpCount)
            }
            .onGeometryChange(for: Double.self) { $0.size.height } action: { height in
                prompter.setHeights(visible: height)
            }
            .clipped()
            .contentShape(Rectangle())
            .gesture(WindowDragGesture(), isEnabled: windows.isFreeMode)
    }

    private func bullet(_ line: String, index: Int) -> some View {
        let isDimmed = prompter.mode == .still && index != prompter.highlightedLine
        return Text(line)
            .font(Theme.TextStyle.prompter(size: look.textSize))
            .lineSpacing(look.lineSpacing / 2)
            .foregroundStyle(Theme.Palette.prompter(look.textColor))
            // K9: a dark edge keeps the text readable over a light app.
            .shadow(color: Theme.Palette.textOutline, radius: Theme.Teleprompter.outlineRadius)
            .shadow(color: Theme.Palette.textOutline, radius: Theme.Teleprompter.outlineRadius)
            .opacity(isDimmed ? Theme.Opacity.prompterOther : 1)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: Double.self) { proxy in
                proxy.frame(in: .named("prompter")).minY
            } action: { top in
                prompter.setTop(top, ofLine: index)
            }
    }

    // MARK: - Sliders

    /// Opacity, and the speed when text is moving. They float over the text while the mouse
    /// is on the panel, so nothing jumps (K8).
    private var sliders: some View {
        HStack(spacing: Theme.Spacing.l) {
            labeledSlider(
                icon: "circle.lefthalf.filled", valueText: "\(Int((look.backgroundOpacity * 100).rounded()))%",
                value: Binding(
                    get: { look.backgroundOpacity },
                    set: { app.settings.value.prompter.backgroundOpacity = $0 }
                ),
                range: 0...1, step: 0.05, label: "Opacity"
            )
            if prompter.mode == .moving {
                labeledSlider(
                    icon: "speedometer", valueText: "\(Int(prompter.speed))",
                    value: Binding(get: { prompter.speed }, set: { prompter.setSpeed($0) }),
                    range: PrompterSettings.speeds, step: PrompterSettings.speedStep, label: "Text speed"
                )
            }
        }
        .padding(.horizontal, Theme.Spacing.m)
        // Its own solid backing, so you can still find it when the panel is clear.
        .background(Theme.Palette.stage, in: Capsule())
        .overlay { Capsule().strokeBorder(Theme.Palette.border, lineWidth: Theme.Stroke.hairline) }
        .onHover { windows.setPointerOnControl($0) }
    }

    private func labeledSlider(
        icon: String, valueText: String, value: Binding<Double>,
        range: ClosedRange<Double>, step: Double, label: String
    ) -> some View {
        HStack(spacing: Theme.Spacing.xs) {
            Image(systemName: icon)
                .accessibilityHidden(true)
            SpeedSlider(value: value, range: range, step: step, label: label)
                .frame(maxWidth: Theme.Control.prompterSlider)
            Text(valueText)
                .monospacedDigit()
                .frame(width: Theme.Control.sliderValue, alignment: .trailing)
        }
        .font(Theme.TextStyle.caption)
        .foregroundStyle(Theme.Palette.textSecondary)
        .help(label)
    }

    // MARK: - Controls

    private var controls: some View {
        HStack(spacing: Theme.Spacing.xs) {
            status
            Spacer(minLength: 0)
            if let notice = windows.notice ?? app.recorder.message, !windows.isHovering {
                Text(notice)
                    .font(Theme.TextStyle.caption)
                    .foregroundStyle(Theme.Palette.warning)
                    .lineLimit(2)
                Spacer(minLength: 0)
            }
            if windows.isHovering {
                // A narrow panel drops two buttons instead of cutting them off.
                ViewThatFits(in: .horizontal) {
                    buttons(isCompact: false)
                    buttons(isCompact: true)
                }
            }
        }
        // Leave room for the resize handle in the corner.
        .padding(.trailing, windows.isHovering ? Theme.Control.resizeGrip : 0)
    }

    /// Always visible, and beside the text instead of over it, so you can read the first line
    /// while the numbers count down (H2, H5).
    @ViewBuilder private var status: some View {
        if let remaining = app.recorder.countdownRemaining {
            HStack(spacing: Theme.Spacing.xs) {
                LiveDot(color: Theme.Palette.record, isPulsing: false)
                Text("\(remaining)")
                    .font(Theme.TextStyle.timer)
                    .foregroundStyle(Theme.Palette.textPrimary)
            }
            .accessibilityElement()
            .accessibilityLabel("Recording starts in \(remaining)")
        } else {
            if let badge { StatusBadge(kind: badge) }
            if let seconds = prompter.secondsUntilMoving {
                PrompterWaitLabel(seconds: seconds)
            }
        }
    }

    private func buttons(isCompact: Bool) -> some View {
        HStack(spacing: Theme.Spacing.m) {
            HStack(spacing: Theme.Spacing.xs) {
                if !isCompact {
                    IconButton(systemName: "backward.end.fill", label: "Back to the top") { prompter.restart() }
                }
                IconButton(systemName: "chevron.up", label: "Previous bullet") { prompter.move(by: -1) }
                if prompter.mode == .moving {
                    RoundButton(
                        systemName: prompter.isPlaying ? "pause.fill" : "play.fill",
                        label: prompter.isPlaying ? "Pause text" : "Play text",
                        kind: .primary, size: Theme.Control.iconSize
                    ) { prompter.togglePlay() }
                }
                IconButton(systemName: "chevron.down", label: "Next bullet") { prompter.move(by: 1) }
            }
            HStack(spacing: Theme.Spacing.xs) {
                if !isCompact {
                    IconButton(
                        systemName: "text.line.first.and.arrowtriangle.forward", label: "Moving text",
                        isOn: prompter.mode == .moving
                    ) { prompter.setMode(prompter.mode == .moving ? .still : .moving) }
                }
                if windows.isFreeMode {
                    IconButton(systemName: "rectangle.topthird.inset.filled", label: "Back to the notch") {
                        windows.backToNotch()
                    }
                } else {
                    IconButton(systemName: "arrow.up.and.down.and.arrow.left.and.right", label: "Move it anywhere") {
                        windows.setFreeMode(true)
                    }
                }
                IconButton(systemName: "xmark", label: "Hide teleprompter") { windows.hide() }
            }
        }
    }

    private var badge: StatusBadge.Kind? {
        guard app.recorder.isBusy else { return nil }
        return switch app.capture.phase {
        case .recording, .pausing: .recording
        case .paused, .resuming: .paused
        case .idle, .starting, .saving: nil
        }
    }
}
