import SwiftUI
import TeleprompterCore

/// The takes of one section: play, mark best, trim, rename, delete (I1–I4).
struct TakesListView: View {
    let app: AppState
    let sectionID: TopicSection.ID

    @State private var playing: Take?
    @State private var deleting: Take?
    @State private var renaming: Take?
    @State private var trimming: Take?

    private var library: TopicLibrary { app.library }

    private var recorder: RecordingCoordinator { app.recorder }

    /// Newest first. During a retake, the take you are redoing stands in for the new recording.
    private var takes: [Take] {
        (library.topic?.takes(for: sectionID) ?? [])
            .filter { recorder.retakingTakeID == nil || $0.status != .recording }
            .reversed()
    }

    private var bestID: Take.ID? { library.topic?.bestTake(for: sectionID)?.id }

    var body: some View {
        VStack(spacing: Theme.Spacing.s) {
            if takes.isEmpty {
                Text("No takes yet. Press the red button to record one.")
                    .font(Theme.TextStyle.body)
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(takes) { row($0) }
        }
        .sheet(item: $playing) { take in
            if let stored = library.current {
                PlayerSheet(title: take.displayName, url: stored.url(for: take))
            }
        }
        .sheet(item: $trimming) { take in
            if let stored = library.current {
                TrimSheet(app: app, take: take, url: stored.url(for: take))
            }
        }
        .sheet(item: $renaming) { take in
            NameSheet(
                title: "Rename take", actionTitle: "Rename", initialName: take.name ?? "",
                placeholder: "Take \(take.number)",
                note: { name in
                    name.trimmingCharacters(in: .whitespaces).isEmpty
                        ? "Leave it empty to go back to “Take \(take.number)”. The file name stays."
                        : "The file becomes “\(FileNaming.customTakeFileName(for: name))”."
                },
                allowsEmpty: true
            ) { library.renameTake(take, to: $0) }
        }
        .confirmationDialog(
            deleteTitle,
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            presenting: deleting
        ) { take in
            Button(take.isMissing ? "Remove from list" : "Move to Trash", role: .destructive) {
                library.deleteTake(take)
            }
            Button("Cancel", role: .cancel) {}
        } message: { take in
            Text(take.isMissing
                ? "Its video file is not in the takes folder. Only the entry is removed."
                : "“\(take.fileName)” moves to the Trash. You can get it back from there.")
        }
    }

    private var deleteTitle: String {
        deleting.map { "Delete “\($0.displayName)”?" } ?? "Delete take?"
    }

    private func row(_ take: Take) -> some View {
        let isBest = bestID == take.id
        let isRecording = take.status == .recording || recorder.retakingTakeID == take.id
        return HStack(spacing: Theme.Spacing.s) {
            IconButton(systemName: "play.fill", label: "Play \(take.displayName)") { playing = take }
                .disabled(!take.isUsable || isRecording)
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(take.displayName)
                    .font(Theme.TextStyle.bodyStrong)
                details(take, isRecording: isRecording)
                    .font(Theme.TextStyle.caption.monospacedDigit())
            }
            .lineLimit(1)
            .truncationMode(.tail)
            .help(take.fileName)
            Spacer(minLength: 0)
            HStack(spacing: Theme.Spacing.xs) {
                IconButton(
                    systemName: isBest ? "star.fill" : "star",
                    label: isBest ? "Remove best mark" : "Mark as best",
                    isOn: isBest
                ) {
                    library.setBestTake(isBest ? nil : take.id, for: sectionID)
                }
                .disabled(!take.isUsable)
                IconButton(systemName: "scissors", label: "Cut and trim") { trimming = take }
                    .disabled(!take.isUsable || recorder.isBusy)
                menu(take)
                    .disabled(isRecording)
            }
        }
        .padding(Theme.Spacing.s)
        .cardBackground(border: isBest ? Theme.Palette.success : Theme.Palette.border)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(isBest ? "\(take.displayName), best take" : take.displayName)
    }

    private func menu(_ take: Take) -> some View {
        IconMenu(label: "More") {
            Button("Retake", systemImage: "arrow.counterclockwise") {
                app.screen = .record
                recorder.retake(take)
            }
            .disabled(!recorder.canStart)
            Button("Rename…", systemImage: "pencil") { renaming = take }
            Button("Show in Finder", systemImage: "folder") {
                if let stored = library.current {
                    app.system.revealInFinder(take.isMissing ? stored.takesFolder : stored.url(for: take))
                }
            }
            Divider()
            Button("Delete…", systemImage: "trash", role: .destructive) { deleting = take }
        }
    }

    /// The length, or what is wrong with the take. The text carries the meaning, not only the color.
    private func details(_ take: Take, isRecording: Bool) -> some View {
        let (text, color): (String, Color) = if isRecording {
            (take.status == .recording ? "Recording" : "Recording again", Theme.Palette.record)
        } else if take.isMissing {
            ("File missing", Theme.Palette.warning)
        } else if take.status == .failed {
            ("Does not play", Theme.Palette.record)
        } else if take.status == .recovered {
            ("Recovered · \(length(take))", Theme.Palette.warning)
        } else {
            (length(take), Theme.Palette.textSecondary)
        }
        return Text(text).foregroundStyle(color)
    }

    /// "0:42"
    private func length(_ take: Take) -> String {
        let total = Int((take.details.durationSeconds ?? 0).rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// Plays one video.
struct PlayerSheet: View {
    let title: String
    let url: URL

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: Theme.Spacing.m) {
            HStack {
                Text(title)
                    .font(Theme.TextStyle.heading)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button("Close") { dismiss() }
                    .buttonStyle(.theme(.secondary))
                    .keyboardShortcut(.cancelAction)
            }
            MoviePlayerView(url: url)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Corner.medium))
        }
        .padding(Theme.Spacing.l)
        .frame(width: Theme.Layout.playerSheet.width, height: Theme.Layout.playerSheet.height)
        .foregroundStyle(Theme.Palette.textPrimary)
        .background(Theme.Palette.background)
        .preferredColorScheme(.light)
    }
}
