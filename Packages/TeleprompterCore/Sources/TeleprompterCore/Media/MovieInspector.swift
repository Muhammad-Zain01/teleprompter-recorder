import AVFoundation

/// Facts read from a saved video file. It only reads the file.
public struct MovieReport: Equatable, Sendable {
    public let isPlayable: Bool
    public let durationSeconds: Double
    public let fileSizeBytes: Int64
    public let width: Int?
    public let height: Int?
    public let frameRate: Double?
    public let videoCodec: String?
    public let videoSeconds: Double?
    public let audioFormat: String?
    public let audioSampleRate: Double?
    public let audioChannels: Int?
    public let audioSeconds: Double?
    public let videoTrackCount: Int
    public let audioTrackCount: Int

    public var megabytesPerMinute: Double? {
        guard durationSeconds > 0 else { return nil }
        return Double(fileSizeBytes) / 1_000_000 / (durationSeconds / 60)
    }

    /// Audio length minus video length, in milliseconds.
    /// A small number is a good sign, but it does **not** prove that sound and picture are in sync.
    public var trackLengthDifferenceMilliseconds: Double? {
        guard let videoSeconds, let audioSeconds else { return nil }
        return (audioSeconds - videoSeconds) * 1000
    }
}

public enum MovieInspector {
    public static func inspect(_ url: URL) async throws -> MovieReport {
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        let (isPlayable, duration) = try await asset.load(.isPlayable, .duration)
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        let size = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64

        var width: Int?, height: Int?, frameRate: Double?, videoCodec: String?, videoSeconds: Double?
        if let track = videoTracks.first {
            let (naturalSize, rate, formats, range) = try await track.load(
                .naturalSize, .nominalFrameRate, .formatDescriptions, .timeRange
            )
            width = Int(naturalSize.width)
            height = Int(naturalSize.height)
            frameRate = Double(rate)
            videoCodec = formats.first.map { fourCharacters($0.mediaSubType.rawValue) }
            videoSeconds = range.duration.seconds
        }

        var audioFormat: String?, sampleRate: Double?, channels: Int?, audioSeconds: Double?
        if let track = audioTracks.first {
            let (formats, range) = try await track.load(.formatDescriptions, .timeRange)
            if let description = formats.first?.audioStreamBasicDescription {
                audioFormat = fourCharacters(description.mFormatID)
                sampleRate = description.mSampleRate
                channels = Int(description.mChannelsPerFrame)
            }
            audioSeconds = range.duration.seconds
        }

        return MovieReport(
            isPlayable: isPlayable,
            durationSeconds: duration.seconds.isFinite ? duration.seconds : 0,
            fileSizeBytes: size ?? 0,
            width: width, height: height, frameRate: frameRate,
            videoCodec: videoCodec, videoSeconds: videoSeconds,
            audioFormat: audioFormat, audioSampleRate: sampleRate,
            audioChannels: channels, audioSeconds: audioSeconds,
            videoTrackCount: videoTracks.count, audioTrackCount: audioTracks.count
        )
    }

    /// macOS names codecs with four letters, such as "avc1" (H.264) or "lpcm" (lossless).
    private static func fourCharacters(_ code: UInt32) -> String {
        let bytes = [24, 16, 8, 0].map { UInt8((code >> $0) & 0xFF) }
        return String(bytes: bytes, encoding: .macOSRoman)?.trimmingCharacters(in: .whitespaces) ?? "\(code)"
    }
}
