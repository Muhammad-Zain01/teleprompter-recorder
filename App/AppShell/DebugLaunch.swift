#if DEBUG
import AppKit

/// Debug builds only. Lets a launch open a given screen:
///
///     TeleprompterRecorder -InitialScreen record -ShowTeleprompter YES
enum DebugLaunch {
    static func apply(to app: AppState) {
        let defaults = UserDefaults.standard
        if let name = defaults.string(forKey: "InitialScreen"), let screen = AppScreen(rawValue: name) {
            app.screen = screen
        }
        if defaults.bool(forKey: "ShowTeleprompter") {
            app.teleprompter.show()
        }
    }

    /// Saves a picture drawn from the app's own view. It does not capture your screen or camera.
    static func savePicture(of view: NSView, to url: URL) {
        guard let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: image)
        try? image.representation(using: .png, properties: [:])?.write(to: url)
    }
}
#endif
