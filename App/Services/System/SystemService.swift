import AppKit
import Carbon.HIToolbox
import TeleprompterCore

enum PrivacyPane {
    case camera, microphone

    fileprivate var url: URL? {
        let anchor = switch self {
        case .camera: "Privacy_Camera"
        case .microphone: "Privacy_Microphone"
        }
        return URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)")
    }
}

/// Things we ask macOS to do.
protocol SystemServicing {
    /// Free space on the disk that holds `folder`, or `nil` if unknown.
    func freeSpaceBytes(at folder: URL) -> Int64?
    /// A5: shows a file or folder in Finder.
    func revealInFinder(_ url: URL)
    /// I4: throws if the drive has no Trash. The file is then left where it is.
    func moveToTrash(_ url: URL) throws
    /// A3: asks you to pick a folder. `nil` if you cancel.
    func chooseFolder(startingAt url: URL) -> URL?
    func openPrivacySettings(_ pane: PrivacyPane)
    /// Is this shortcut used by an enabled macOS system shortcut?
    func isSystemShortcut(_ shortcut: Shortcut) -> Bool
}

struct MacSystemService: SystemServicing {
    func freeSpaceBytes(at folder: URL) -> Int64? {
        // The folder may not exist yet, so ask about the nearest one that does.
        var url = folder
        while !FileManager.default.fileExists(atPath: url.path), url.pathComponents.count > 1 {
            url.deleteLastPathComponent()
        }
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey]
        guard let values = try? url.resourceValues(forKeys: keys) else { return nil }
        // Some external drives report 0 for the first value, so fall back to the plain one.
        if let important = values.volumeAvailableCapacityForImportantUsage, important > 0 { return important }
        return values.volumeAvailableCapacity.map(Int64.init)
    }

    func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func moveToTrash(_ url: URL) throws {
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }

    func chooseFolder(startingAt url: URL) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Use folder"
        panel.directoryURL = url
        return panel.runModal() == .OK ? panel.url : nil
    }

    func openPrivacySettings(_ pane: PrivacyPane) {
        if let url = pane.url { NSWorkspace.shared.open(url) }
    }

    func isSystemShortcut(_ shortcut: Shortcut) -> Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr,
              let entries = list?.takeRetainedValue() as? [[String: Any]]
        else { return false }
        return entries.contains {
            ($0[kHISymbolicHotKeyEnabled as String] as? Bool) == true
                && ($0[kHISymbolicHotKeyCode as String] as? Int) == Int(shortcut.keyCode)
                && ($0[kHISymbolicHotKeyModifiers as String] as? Int) == Int(shortcut.modifiers)
        }
    }
}
