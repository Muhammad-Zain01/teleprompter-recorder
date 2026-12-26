import AVKit
import SwiftUI
import TeleprompterCore

/// Plays a take and keeps track of the parts you want to keep.
@Observable
final class TrimModel {
    let player: AVPlayer
    private(set) var edit = ClipEdit(duration: 0)
    private(set) var thumbnails: [NSImage] = []
    private(set) var playhead = 0.0
    private(set) var isPlaying = false
    private(set) var isLoaded = false

    @ObservationIgnored private let url: URL
    @ObservationIgnored private var observer: Any?
    @ObservationIgnored private var isSkipping = false

    static let thumbnailCount = 12

    init(url: URL) {
        self.url = url
        player = AVPlayer(url: url)
    }

    func load() async {
        let asset = AVURLAsset(url: url)
        let duration = (try? await asset.load(.duration))?.seconds ?? 0
        edit = ClipEdit(duration: duration.isFinite ? duration : 0)
        isLoaded = true
        observer = player.addPeriodicTimeObserver(
            forInterval: CMTime(value: 1, timescale: 30), queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated { self?.tick(time.seconds) }
        }
        await makeThumbnails(of: asset)
    }

    private func makeThumbnails(of asset: AVURLAsset) async {
        guard edit.duration > 0 else { return }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 240, height: 240)
        let step = edit.duration / Double(Self.thumbnailCount)
        let times = (0..<Self.thumbnailCount).map {
            CMTime(seconds: step * (Double($0) + 0.5), preferredTimescale: 600)
        }
        var images: [NSImage] = []
        for await result in generator.images(for: times) {
            if let image = try? result.image {
                images.append(NSImage(cgImage: image, size: CGSize(width: image.width, height: image.height)))
            }
        }
        thumbnails = images
    }

    private func tick(_ seconds: Double) {
        guard seconds.isFinite, !isSkipping else { return }
        playhead = seconds
        guard isPlaying else { return }
        guard let next = edit.nextKeptTime(from: seconds) else {
            seek(to: edit.kept.last?.end ?? edit.duration)
            return
        }
        // Jump over a removed part and carry on playing.
        if next > seconds + 0.01 {
            isSkipping = true
            playhead = next
            player.seek(to: time(next), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
                Task { @MainActor in self?.isSkipping = false }
            }
        }
    }

    private func time(_ seconds: Double) -> CMTime {
        CMTime(seconds: seconds, preferredTimescale: 600)
    }

    // MARK: - Editing

    /// The part under the playhead. It is the one "Remove part" works on.
    var selectedPart: Int { edit.partIndex(at: playhead) }

    var isSelectedPartRemoved: Bool { edit.parts[selectedPart].isRemoved }

    func setStart(_ seconds: Double) {
        edit.setStart(seconds)
        seek(to: edit.ends.start)
    }

    func setEnd(_ seconds: Double) {
        edit.setEnd(seconds)
        seek(to: edit.ends.end)
    }

    func cut() {
        pause()
        edit.cut(at: playhead)
    }

    func toggleSelectedPart() {
        pause()
        edit.toggle(part: selectedPart)
    }

    func undoAll() {
        pause()
        edit = ClipEdit(duration: edit.duration)
    }

    // MARK: - Playing

    private func pause() {
        player.pause()
        isPlaying = false
    }

    func seek(to seconds: Double) {
        pause()
        playhead = min(max(seconds, 0), edit.duration)
        player.seek(to: time(playhead), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    /// Plays what you keep, from the playhead or from the start.
    func togglePlay() {
        if isPlaying {
            pause()
            return
        }
        let end = edit.kept.last?.end ?? edit.duration
        let from = playhead >= end - 0.05 ? 0 : playhead
        if let start = edit.nextKeptTime(from: from) { seek(to: start) }
        player.play()
        isPlaying = true
    }

    func stop() {
        player.pause()
        isPlaying = false
        if let observer { player.removeTimeObserver(observer) }
        observer = nil
    }
}

/// Trim the ends and cut pieces out of a take. Saving replaces the take's video, after you
/// confirm. The old video goes to the Trash.
struct TrimSheet: View {
    let app: AppState
    let take: Take

    @State private var model: TrimModel
    @State private var isAsking = false
    @State private var isSaving = false
    @Environment(\.dismiss) private var dismiss

    /// Pass `model` only to start with cuts already made, as the self-test does.
    init(app: AppState, take: Take, url: URL, model: TrimModel? = nil) {
        self.app = app
        self.take = take
        _model = State(initialValue: model ?? TrimModel(url: url))
    }

    private var edit: ClipEdit { model.edit }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text("Cut and trim “\(take.displayName)”").font(Theme.TextStyle.title)
                Text("To remove a mistake: press Cut where it starts and where it ends, "
                    + "click that part, then press Remove part.")
                    .font(Theme.TextStyle.body)
                    .foregroundStyle(Theme.Palette.textSecondary)
            }

            TrimPlayerView(player: model.player)
                .background(Theme.Palette.stage)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Corner.medium))
                .accessibilityLabel("Video preview")

            tools
                .disabled(!model.isLoaded || isSaving)

            Filmstrip(model: model)
                .frame(height: Theme.Layout.filmstripHeight)
                .disabled(!model.isLoaded || isSaving)

            HStack(spacing: Theme.Spacing.l) {
                timeLabel("Original", edit.duration)
                timeLabel("New length", edit.keptLength)
                Spacer()
                if isSaving {
                    ProgressView().controlSize(.small)
                    Text("Saving…").foregroundStyle(Theme.Palette.textSecondary)
                }
                Button("Cancel") { dismiss() }
                    .buttonStyle(.theme(.secondary))
                    .keyboardShortcut(.cancelAction)
                    .disabled(isSaving)
                Button("Save") { isAsking = true }
                    .buttonStyle(.theme(.primary))
                    .disabled(!model.isLoaded || edit.isUnchanged || isSaving)
            }
        }
        .padding(Theme.Spacing.xl)
        .frame(width: Theme.Layout.trimSheet.width, height: Theme.Layout.trimSheet.height)
        .foregroundStyle(Theme.Palette.textPrimary)
        .background(Theme.Palette.background)
        .preferredColorScheme(.light)
        .interactiveDismissDisabled(isSaving)
        .confirmationDialog("Replace “\(take.displayName)” with the edited video?", isPresented: $isAsking) {
            Button("Replace", action: save)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It keeps its name. The old video goes to the Trash, so you can get it back.")
        }
        .task { await model.load() }
        .onDisappear { model.stop() }
    }

    private var tools: some View {
        HStack(spacing: Theme.Spacing.s) {
            IconButton(
                systemName: model.isPlaying ? "pause.fill" : "play.fill",
                label: model.isPlaying ? "Pause" : "Play what you keep"
            ) { model.togglePlay() }
            .keyboardShortcut(.space, modifiers: [])
            Text(TrimRange.label(model.playhead))
                .font(Theme.TextStyle.bodyStrong.monospacedDigit())
            Spacer()
            Button("Cut", systemImage: "scissors") { model.cut() }
                .keyboardShortcut("c", modifiers: [])
                .disabled(!edit.canCut(at: model.playhead))
                .help("Cut at the white line (C)")
            Button(
                model.isSelectedPartRemoved ? "Put part back" : "Remove part",
                systemImage: model.isSelectedPartRemoved ? "arrow.uturn.backward" : "trash"
            ) { model.toggleSelectedPart() }
                .keyboardShortcut(.delete, modifiers: [])
                .disabled(!edit.canToggle(part: model.selectedPart))
                .help("The outlined part (Delete key)")
            Button("Start here") { model.setStart(model.playhead) }
                .help("Drop everything before the white line")
            Button("End here") { model.setEnd(model.playhead) }
                .help("Drop everything after the white line")
            IconButton(systemName: "arrow.counterclockwise", label: "Undo all cuts") { model.undoAll() }
                .disabled(edit.cuts.isEmpty && edit.isUnchanged)
        }
        .buttonStyle(.theme(.secondary))
    }

    private func timeLabel(_ title: String, _ seconds: Double) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            Text(title)
                .font(Theme.TextStyle.caption)
                .foregroundStyle(Theme.Palette.textSecondary)
            Text(TrimRange.label(seconds)).font(Theme.TextStyle.bodyStrong.monospacedDigit())
        }
    }

    private func save() {
        model.stop()
        isSaving = true
        let spans = edit.kept
        Task {
            await app.library.replaceTake(take, keeping: spans)
            isSaving = false
            dismiss()
        }
    }
}

/// Pictures from the take, with the part you keep framed in yellow.
private struct Filmstrip: View {
    let model: TrimModel

    @Environment(\.isEnabled) private var isEnabled

    private static let space = "filmstrip"

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let edit = model.edit
            let range = edit.ends
            let x = { (seconds: Double) in edit.duration > 0 ? seconds / edit.duration * width : 0 }
            let time = { (x: CGFloat) in min(max(x / max(width, 1), 0), 1) * edit.duration }

            ZStack(alignment: .leading) {
                pictures(width: width, height: proxy.size.height)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space)).onChanged {
                        model.seek(to: time($0.location.x))
                    })

                // The parts that are cut off are dimmed.
                Theme.Palette.stage.opacity(Theme.Opacity.scrim)
                    .frame(width: x(range.start))
                    .allowsHitTesting(false)
                Theme.Palette.stage.opacity(Theme.Opacity.scrim)
                    .frame(width: max(width - x(range.end), 0))
                    .offset(x: x(range.end))
                    .allowsHitTesting(false)

                // Removed parts are dark, with a cross.
                ForEach(Array(edit.parts.enumerated()), id: \.offset) { _, part in
                    if part.isRemoved {
                        Theme.Palette.stage.opacity(Theme.Opacity.removedPart)
                            .overlay {
                                Image(systemName: "xmark")
                                    .font(Theme.TextStyle.heading)
                                    .foregroundStyle(Theme.Palette.knob)
                            }
                            .frame(width: max(x(part.span.end) - x(part.span.start), 0))
                            .clipped()
                            .offset(x: x(part.span.start))
                            .allowsHitTesting(false)
                    }
                }

                // The outlined part is the one under the white line.
                if !edit.cuts.isEmpty {
                    let part = edit.parts[model.selectedPart].span
                    Rectangle()
                        .strokeBorder(Theme.Palette.knob, lineWidth: Theme.Stroke.focus)
                        .padding(.vertical, Theme.Stroke.recordRing)
                        .frame(width: max(x(part.end) - x(part.start), 0))
                        .offset(x: x(part.start))
                        .allowsHitTesting(false)
                }

                ForEach(edit.cuts, id: \.self) { cut in
                    Rectangle()
                        .fill(Theme.Palette.accent)
                        .frame(width: Theme.Stroke.recordRing)
                        .offset(x: x(cut) - Theme.Stroke.recordRing / 2)
                        .allowsHitTesting(false)
                }

                RoundedRectangle(cornerRadius: Theme.Corner.small)
                    .strokeBorder(Theme.Palette.accent, lineWidth: Theme.Stroke.recordRing)
                    .frame(width: max(x(range.end) - x(range.start), 0))
                    .offset(x: x(range.start))
                    .allowsHitTesting(false)

                Rectangle()
                    .fill(Theme.Palette.knob)
                    .frame(width: Theme.Stroke.focus)
                    .shadow(color: Theme.Shadow.color, radius: Theme.Stroke.focus)
                    .offset(x: x(model.playhead) - Theme.Stroke.hairline)
                    .allowsHitTesting(false)

                handle(label: "Start of the part you keep", edge: .leading)
                    .offset(x: x(range.start))
                    .highPriorityGesture(drag { model.setStart(time($0)) })
                handle(label: "End of the part you keep", edge: .trailing)
                    .offset(x: x(range.end) - Theme.Layout.trimHandle)
                    .highPriorityGesture(drag { model.setEnd(time($0)) })
            }
            .coordinateSpace(.named(Self.space))
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.Corner.small))
        .opacity(isEnabled ? 1 : Theme.Opacity.disabled)
    }

    private func pictures(width: CGFloat, height: CGFloat) -> some View {
        let count = max(model.thumbnails.count, 1)
        let tile = width / CGFloat(count)
        return HStack(spacing: 0) {
            if model.thumbnails.isEmpty {
                Theme.Palette.surfaceHover
            }
            ForEach(Array(model.thumbnails.enumerated()), id: \.offset) { _, image in
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: tile, height: height)
                    .clipped()
            }
        }
        .frame(width: width, height: height)
        .background(Theme.Palette.stage)
    }

    private func drag(_ onChange: @escaping (CGFloat) -> Void) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { onChange($0.location.x) }
    }

    private func handle(label: String, edge: HorizontalEdge) -> some View {
        UnevenRoundedRectangle(
            topLeadingRadius: edge == .leading ? Theme.Corner.small : 0,
            bottomLeadingRadius: edge == .leading ? Theme.Corner.small : 0,
            bottomTrailingRadius: edge == .trailing ? Theme.Corner.small : 0,
            topTrailingRadius: edge == .trailing ? Theme.Corner.small : 0
        )
        .fill(Theme.Palette.accent)
        .overlay {
            Image(systemName: edge == .leading ? "chevron.compact.left" : "chevron.compact.right")
                .font(Theme.TextStyle.bodyStrong)
                .foregroundStyle(Theme.Palette.onAccent)
        }
        .frame(width: Theme.Layout.trimHandle)
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
        }
        .accessibilityLabel(label)
    }
}

/// The video, without the standard controls. The trim screen has its own.
private struct TrimPlayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .none
        view.videoGravity = .resizeAspect
        view.player = player
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
    }
}
