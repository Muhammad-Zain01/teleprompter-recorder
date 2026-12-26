import os

/// Local logs only. See them in the Console app by filtering on the subsystem.
nonisolated enum Log {
    private static let subsystem = "com.teleprompterrecorder.mac"

    static let app = Logger(subsystem: subsystem, category: "app")
    static let capture = Logger(subsystem: subsystem, category: "capture")
    static let windows = Logger(subsystem: subsystem, category: "windows")
}
