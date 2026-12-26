import SwiftUI
import TeleprompterCore

/// Shown after a recording: where it went, and what you can do with it.
struct SavedRecordingCard: View {
    let app: AppState
    let saved: SavedRecording

    @State private var isPlaying = false
    @State private var showsDetails = false
    @State private var isTrimming = false
    @State private var isRenaming = false

    private var take: Take? {
        app.library.topic?.takes.first { $0.id == saved.takeID }
    }

    /// Where the video is now. It moves if you rename the topic.
    private var url: URL {
        guard let take, let stored = app.library.current else { return saved.url }
        return stored.url(for: take)
    }

    private var isBest: Bool {
        guard let sectionID = saved.sectionID, let takeID = saved.takeID else { return false }
        return app.library.topic?.bestTake(for: sectionID)?.id == takeID
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: isFailed ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(isFailed ? Theme.Palette.warning : Theme.Palette.success)
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    Text(isFailed ? "Saved, but it may not play" : "Saved: \(title)")
                        .font(Theme.TextStyle.bodyStrong)
                    if saved.replacedOldVideo {
                        Text("The old video is in the Trash")
                            .font(Theme.TextStyle.caption)
                            .foregroundStyle(Theme.Palette.textSecondary)
                    }
                }
                .lineLimit(1)
                .help(url.lastPathComponent)
                Spacer(minLength: 0)
                IconButton(systemName: "play.fill", label: "Play") { isPlaying = true }
                if let take, let sectionID = saved.sectionID, take.isUsable {
                    IconButton(
                        systemName: isBest ? "star.fill" : "star",
                        label: isBest ? "Remove best mark" : "Mark as best", isOn: isBest
                    ) { app.library.setBestTake(isBest ? nil : take.id, for: sectionID) }
                }
                IconMenu(label: "More") {
                    if let take {
                        Button("Cut and trim…", systemImage: "scissors") { isTrimming = true }
                            .disabled(!take.isUsable || app.recorder.isBusy)
                        Button("Rename…", systemImage: "pencil") { isRenaming = true }
                    }
                    Button("Show in Finder", systemImage: "folder") { app.system.revealInFinder(url) }
                    if saved.report != nil {
                        Button("File details", systemImage: "info.circle") { showsDetails = true }
                    }
                }
                IconButton(systemName: "xmark", label: "Dismiss") { app.recorder.dismissSaved() }
            }
            if let mismatch {
                Text(mismatch)
                    .font(Theme.TextStyle.caption)
                    .foregroundStyle(Theme.Palette.warning)
            }
        }
        .padding(Theme.Spacing.m)
        .cardBackground(corner: Theme.Corner.large)
        .sheet(isPresented: $isPlaying) {
            PlayerSheet(title: url.lastPathComponent, url: url)
        }
        .sheet(isPresented: $showsDetails) {
            if let report = saved.report { RecordingReportSheet(report: report) }
        }
        .sheet(isPresented: $isTrimming) {
            if let take { TrimSheet(app: app, take: take, url: url) }
        }
        .sheet(isPresented: $isRenaming) {
            if let take {
                NameSheet(
                    title: "Rename take", actionTitle: "Rename", initialName: take.name ?? "",
                    placeholder: "Take \(take.number)", allowsEmpty: true
                ) { app.library.renameTake(take, to: $0) }
            }
        }
    }

    /// Follows a rename.
    private var title: String {
        guard let take, take.name != nil else { return saved.title }
        return take.displayName
    }

    private var isFailed: Bool {
        take?.status == .failed || saved.report?.movie.isPlayable == false
    }

    /// E6: say so if the file is not the size and frame rate you picked.
    private var mismatch: String? {
        guard let report = saved.report, let asked = report.requestedFormat,
              let chosen = app.capture.formats.first(where: { $0.label == asked }),
              let width = report.movie.width, let height = report.movie.height,
              let rate = report.movie.frameRate
        else { return nil }
        let matches = width == chosen.width && height == chosen.height && abs(rate - chosen.frameRate) < 1.5
        return matches ? nil
            : "You asked for \(asked), but the file is \(width) × \(height) at \(Int(rate.rounded())) fps."
    }
}
