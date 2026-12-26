import AVFoundation

enum CaptureAccess {
    case notAsked, granted, denied
}

/// Camera and microphone permission.
enum PermissionService {
    static func access(for type: AVMediaType) -> CaptureAccess {
        switch AVCaptureDevice.authorizationStatus(for: type) {
        case .authorized: .granted
        case .notDetermined: .notAsked
        case .denied, .restricted: .denied
        @unknown default: .denied
        }
    }

    /// Shows the macOS permission question, only if it was never answered.
    static func request(_ type: AVMediaType) async {
        guard access(for: type) == .notAsked else { return }
        _ = await AVCaptureDevice.requestAccess(for: type)
    }
}
