import AVFoundation

/// macOS can change the picture or sound before any app sees it. These reads let us warn you.
nonisolated enum CaptureEffects {
    /// Camera effects that would be saved into the video.
    static func activeCameraEffects(cameraID: String) -> [String] {
        guard let camera = AVCaptureDevice(uniqueID: cameraID) else { return [] }
        var effects: [String] = []
        if camera.isCenterStageActive { effects.append("Center Stage") }
        if camera.isPortraitEffectActive { effects.append("Portrait") }
        if camera.isStudioLightActive { effects.append("Studio Light") }
        if camera.isBackgroundReplacementActive { effects.append("Background replacement") }
        if AVCaptureDevice.reactionEffectGesturesEnabled, camera.activeFormat.reactionEffectsSupported {
            effects.append("Reaction gestures")
        }
        return effects
    }

    /// The macOS Mic Mode, if it is anything other than Standard.
    static func specialMicrophoneMode() -> String? {
        switch AVCaptureDevice.activeMicrophoneMode {
        case .voiceIsolation: "Voice Isolation"
        case .wideSpectrum: "Wide Spectrum"
        default: nil
        }
    }
}
