import Foundation

/// Fixed facts about the app that both the core and the UI need.
public enum AppInfo {
    public static let displayName = "Teleprompter Recorder"

    /// Where topics are saved unless you choose another folder (A3):
    /// `~/Movies/TeleprompterRecorder/`
    public static var defaultSaveFolder: URL {
        URL.moviesDirectory.appending(path: "TeleprompterRecorder", directoryHint: .isDirectory)
    }
}
