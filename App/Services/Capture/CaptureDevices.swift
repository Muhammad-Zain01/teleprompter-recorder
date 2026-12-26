import AVFoundation

/// Reads the cameras, microphones and formats that macOS reports (E1, F1, E6).
nonisolated enum CaptureDevices {
    static func cameras() -> [CaptureDeviceInfo] {
        list([.builtInWideAngleCamera, .external, .continuityCamera, .deskViewCamera], for: .video)
    }

    static func microphones() -> [CaptureDeviceInfo] {
        list([.microphone], for: .audio)
    }

    private static func list(_ types: [AVCaptureDevice.DeviceType], for media: AVMediaType) -> [CaptureDeviceInfo] {
        AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: media, position: .unspecified)
            .devices
            .map { device in
                let isBuiltIn = media == .video
                    ? device.deviceType == .builtInWideAngleCamera
                    : device.uniqueID.hasPrefix("BuiltIn")
                return CaptureDeviceInfo(id: device.uniqueID, name: device.localizedName, isBuiltIn: isBuiltIn)
            }
    }

    /// One choice for each size and frame rate, largest first. Sizes below 480 lines are left out.
    static func formats(forCameraID id: String) -> [VideoFormatChoice] {
        guard let camera = AVCaptureDevice(uniqueID: id) else { return [] }
        var choices: [String: VideoFormatChoice] = [:]

        for (index, format) in camera.formats.enumerated() {
            let size = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            guard size.height >= 480 else { continue }

            for range in format.videoSupportedFrameRateRanges {
                let common = [24.0, 30, 60].filter { $0 >= range.minFrameRate && $0 <= range.maxFrameRate }
                for rate in common + [range.maxFrameRate] {
                    let choice = VideoFormatChoice(
                        formatIndex: index, width: Int(size.width), height: Int(size.height), frameRate: rate
                    )
                    if choices[choice.id] == nil { choices[choice.id] = choice }
                }
            }
        }
        return choices.values.sorted {
            ($0.height, $0.width, $0.frameRate) > ($1.height, $1.width, $1.frameRate)
        }
    }
}
