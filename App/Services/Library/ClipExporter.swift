import AVFoundation
import TeleprompterCore

enum ClipExportError: LocalizedError {
    case noVideo
    case failed

    var errorDescription: String? {
        switch self {
        case .noVideo: "This file has no picture to edit."
        case .failed: "macOS couldn't write the edited video."
        }
    }
}

/// Joins the parts you keep into a new video file. It only reads the original.
///
/// The video is written again, with the same size, codec and data rate. Copying it as it is
/// would be quicker, but then the removed pieces can stay hidden inside the file, and some
/// editors show them. Nothing is done to the sound: it is only saved again.
enum ClipExporter {
    nonisolated static func export(from source: URL, to target: URL, keeping spans: [TimeSpan]) async throws {
        let asset = AVURLAsset(url: source, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let video = try await asset.loadTracks(withMediaType: .video).first, !spans.isEmpty else {
            throw ClipExportError.noVideo
        }
        let audio = try await asset.loadTracks(withMediaType: .audio).first

        // Line the kept pieces up one after another. Picture and sound use the same times.
        let composition = AVMutableComposition()
        let videoTrack = try await joined(video, keeping: spans, in: composition, type: .video)
        var audioTrack: AVMutableCompositionTrack?
        if let audio {
            audioTrack = try await joined(audio, keeping: spans, in: composition, type: .audio)
        }

        let reader = try AVAssetReader(asset: composition)
        let writer = try AVAssetWriter(outputURL: target, fileType: .mov)
        var pipes: [(output: AVAssetReaderOutput, input: AVAssetWriterInput)] = []

        let (size, transform, frameRate, dataRate, videoFormats) = try await video.load(
            .naturalSize, .preferredTransform, .nominalFrameRate, .estimatedDataRate, .formatDescriptions
        )
        let videoOutput = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        ])
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings(
            size: size, frameRate: frameRate, dataRate: dataRate, format: videoFormats.first
        ))
        videoInput.transform = transform
        pipes.append((videoOutput, videoInput))

        if let audio, let audioTrack, let format = try await audio.load(.formatDescriptions).first,
           let description = format.audioStreamBasicDescription {
            let settings = audioSettings(description, layout: channelLayout(of: format))
            let audioOutput = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: settings.reading)
            pipes.append((audioOutput, AVAssetWriterInput(mediaType: .audio, outputSettings: settings.writing)))
        }

        for pipe in pipes {
            pipe.input.expectsMediaDataInRealTime = false
            guard reader.canAdd(pipe.output), writer.canAdd(pipe.input) else { throw ClipExportError.failed }
            reader.add(pipe.output)
            writer.add(pipe.input)
        }
        guard reader.startReading() else { throw reader.error ?? ClipExportError.failed }
        guard writer.startWriting() else { throw writer.error ?? ClipExportError.failed }
        writer.startSession(atSourceTime: .zero)

        do {
            // Feed whichever side the writer is ready for, until both are done.
            var open = Array(pipes.indices)
            while !open.isEmpty {
                try Task.checkCancellation()
                var wrote = false
                for index in open where pipes[index].input.isReadyForMoreMediaData {
                    if let sample = pipes[index].output.copyNextSampleBuffer() {
                        guard pipes[index].input.append(sample) else { throw writer.error ?? ClipExportError.failed }
                    } else {
                        pipes[index].input.markAsFinished()
                        open.removeAll { $0 == index }
                    }
                    wrote = true
                }
                if writer.status == .failed { throw writer.error ?? ClipExportError.failed }
                if !wrote { try await Task.sleep(for: .milliseconds(2)) }
            }
            guard reader.status == .completed else { throw reader.error ?? ClipExportError.failed }
            writer.endSession(atSourceTime: composition.duration)
            await writer.finishWriting()
            guard writer.status == .completed else { throw writer.error ?? ClipExportError.failed }
        } catch {
            reader.cancelReading()
            writer.cancelWriting()
            throw error
        }
    }

    nonisolated private static func joined(
        _ track: AVAssetTrack, keeping spans: [TimeSpan],
        in composition: AVMutableComposition, type: AVMediaType
    ) async throws -> AVMutableCompositionTrack {
        guard let result = composition.addMutableTrack(
            withMediaType: type, preferredTrackID: kCMPersistentTrackID_Invalid
        ) else { throw ClipExportError.failed }
        let available = try await track.load(.timeRange)
        var cursor = CMTime.zero
        for span in spans {
            let wanted = CMTimeRange(
                start: CMTime(seconds: span.start, preferredTimescale: 48_000),
                end: CMTime(seconds: span.end, preferredTimescale: 48_000)
            )
            // Sound and picture can end a few milliseconds apart.
            let range = wanted.intersection(available)
            if !range.isEmpty {
                try result.insertTimeRange(range, of: track, at: cursor + (range.start - wanted.start))
            }
            cursor = cursor + wanted.duration
        }
        return result
    }

    nonisolated private static func videoSettings(
        size: CGSize, frameRate: Float, dataRate: Float, format: CMFormatDescription?
    ) -> [String: Any] {
        let isHEVC = format?.mediaSubType == .hevc
        var compression: [String: Any] = [
            AVVideoAverageBitRateKey: max(Int(dataRate), 2_000_000),
            AVVideoExpectedSourceFrameRateKey: max(Int(frameRate.rounded()), 1)
        ]
        if !isHEVC { compression[AVVideoProfileLevelKey] = AVVideoProfileLevelH264HighAutoLevel }
        var settings: [String: Any] = [
            AVVideoCodecKey: isHEVC ? AVVideoCodecType.hevc : AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
            AVVideoCompressionPropertiesKey: compression
        ]
        // Keep the colors labelled the same way.
        func label(_ key: CFString) -> String? {
            format.flatMap { CMFormatDescriptionGetExtension($0, extensionKey: key) as? String }
        }
        if let primaries = label(kCMFormatDescriptionExtension_ColorPrimaries),
           let transfer = label(kCMFormatDescriptionExtension_TransferFunction),
           let matrix = label(kCMFormatDescriptionExtension_YCbCrMatrix) {
            settings[AVVideoColorPropertiesKey] = [
                AVVideoColorPrimariesKey: primaries,
                AVVideoTransferFunctionKey: transfer,
                AVVideoYCbCrMatrixKey: matrix
            ]
        }
        return settings
    }

    nonisolated private static func channelLayout(of format: CMFormatDescription) -> Data? {
        var size = 0
        return CMAudioFormatDescriptionGetChannelLayout(format, sizeOut: &size)
            .map { Data(bytes: $0, count: size) }
    }

    /// Lossless sound stays lossless. Compressed sound is saved as AAC again.
    nonisolated private static func audioSettings(
        _ source: AudioStreamBasicDescription, layout: Data?
    ) -> (reading: [String: Any], writing: [String: Any]) {
        let isLossless = source.mFormatID == kAudioFormatLinearPCM
        let channels = Int(source.mChannelsPerFrame)
        let isFloat = !isLossless || source.mFormatFlags & kAudioFormatFlagIsFloat != 0
        let bits = isLossless ? Int(source.mBitsPerChannel) : 32

        var pcm: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: source.mSampleRate,
            AVNumberOfChannelsKey: channels,
            AVLinearPCMBitDepthKey: bits,
            AVLinearPCMIsFloatKey: isFloat,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        // macOS needs to know the speaker layout when there are more than two channels.
        if channels > 2 {
            var discrete = AudioChannelLayout()
            discrete.mChannelLayoutTag = kAudioChannelLayoutTag_DiscreteInOrder | UInt32(channels)
            pcm[AVChannelLayoutKey] = layout
                ?? Data(bytes: &discrete, count: MemoryLayout<AudioChannelLayout>.size)
        }
        if isLossless || channels > 2 { return (pcm, pcm) }

        let aac: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: source.mSampleRate,
            AVNumberOfChannelsKey: channels,
            // 128 kb/s for each channel, less for microphones with a low sample rate.
            AVEncoderBitRateKey: channels * min(128_000, Int(source.mSampleRate) * 3)
        ]
        return (pcm, aac)
    }
}
