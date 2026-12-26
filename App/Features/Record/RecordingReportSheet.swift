import SwiftUI
import TeleprompterCore

/// What was really saved: size, frame rate, audio format and file size.
struct RecordingReportSheet: View {
    let report: RecordingReport

    @Environment(\.dismiss) private var dismiss

    private var movie: MovieReport { report.movie }

    var body: some View {
        SheetFrame(title: "File details") {
            Text(report.url.lastPathComponent)
                .font(Theme.TextStyle.caption)
                .foregroundStyle(Theme.Palette.textSecondary)
                .textSelection(.enabled)

            Grid(alignment: .leading, horizontalSpacing: Theme.Spacing.l, verticalSpacing: Theme.Spacing.xs) {
                ForEach(rows, id: \.0) { name, value in
                    GridRow {
                        Text(name).foregroundStyle(Theme.Palette.textSecondary)
                        Text(value).textSelection(.enabled)
                    }
                }
            }
            .font(Theme.TextStyle.body)

            Text("Matching track lengths do not prove sync. Play the video and check it.")
                .font(Theme.TextStyle.caption)
                .foregroundStyle(Theme.Palette.warning)
        } buttons: {
            Button("Close") { dismiss() }
                .buttonStyle(.theme(.secondary))
                .keyboardShortcut(.cancelAction)
        }
    }

    private var rows: [(String, String)] {
        var rows: [(String, String)] = [
            ("Opens and plays", movie.isPlayable ? "Yes" : "No"),
            ("Length", seconds(movie.durationSeconds)),
            ("Tracks", "\(movie.videoTrackCount) video, \(movie.audioTrackCount) audio"),
            ("Video", video)
        ]
        if let requested = report.requestedFormat { rows.append(("Video asked for", requested)) }
        rows.append(("Audio", audio))
        if let lossless = report.requestedLosslessAudio {
            rows.append(("Audio asked for", lossless ? "Lossless" : "Standard"))
        }
        if let difference = movie.trackLengthDifferenceMilliseconds {
            rows.append(("Audio minus video length", "\(Int(difference.rounded())) ms"))
        }
        if let pauses = report.pauseCount { rows.append(("Pauses", "\(pauses)")) }
        rows.append(("Size", fileSize))
        return rows
    }

    private var video: String {
        guard let width = movie.width, let height = movie.height else { return "No video" }
        let rate = movie.frameRate.map { $0.formatted(.number.precision(.fractionLength(2))) } ?? "?"
        return "\(width) × \(height), \(rate) fps, \(movie.videoCodec ?? "?")"
    }

    private var audio: String {
        guard let format = movie.audioFormat else { return "No audio" }
        let rate = movie.audioSampleRate.map { "\(Int($0)) Hz" } ?? "?"
        return "\(format), \(rate), \(movie.audioChannels ?? 0) channel(s)"
    }

    private var fileSize: String {
        let total = ByteCountFormatter.string(fromByteCount: movie.fileSizeBytes, countStyle: .file)
        guard let perMinute = movie.megabytesPerMinute else { return total }
        return "\(total), about \(Int(perMinute.rounded())) MB per minute"
    }

    private func seconds(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(2)))) s"
    }
}
