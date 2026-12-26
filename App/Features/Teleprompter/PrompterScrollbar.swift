import SwiftUI
import TeleprompterCore

/// Shows where you are in the text. Drag it, or press the track to jump there.
struct PrompterScrollbar: View {
    let prompter: PrompterController
    /// True while the mouse is over the teleprompter.
    let isActive: Bool

    @State private var grab: Double?

    var body: some View {
        GeometryReader { proxy in
            let bar = ScrollbarGeometry(
                track: proxy.size.height, limit: prompter.scrollLimit,
                minimumThumb: Theme.Teleprompter.scrollThumbMinimum
            )
            let width = isActive ? Theme.Teleprompter.scrollThumbWide : Theme.Teleprompter.scrollThumb

            ZStack(alignment: .top) {
                Capsule()
                    .fill(Theme.Palette.scrollTrack)
                    .frame(width: width)
                    .opacity(isActive ? 1 : 0)
                Capsule()
                    .fill(Theme.Palette.scrollThumb)
                    // K9: still visible over a light app.
                    .shadow(color: Theme.Palette.textOutline, radius: Theme.Teleprompter.outlineRadius)
                    .frame(width: width, height: bar.thumb)
                    .offset(y: bar.thumbStart(at: prompter.textOffset))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            // The whole strip takes the mouse, not just the thin line.
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let held = grab ?? bar.grab(at: drag.startLocation.y, offset: prompter.textOffset)
                        grab = held
                        prompter.holdText(true)
                        prompter.moveText(to: bar.offset(forThumbStart: drag.location.y - held))
                    }
                    .onEnded { _ in
                        grab = nil
                        prompter.holdText(false)
                    }
            )
        }
        .frame(width: Theme.Teleprompter.scrollbarWidth)
        .accessibilityElement()
        .accessibilityLabel("Text scrollbar")
        .accessibilityAdjustableAction { direction in
            prompter.move(by: direction == .increment ? 1 : -1)
        }
    }
}
