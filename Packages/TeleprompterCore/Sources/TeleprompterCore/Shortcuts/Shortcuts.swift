import Foundation

/// A key with its modifier keys, using the numbers macOS uses for global shortcuts.
public struct Shortcut: Codable, Hashable, Sendable {
    public static let command: UInt32 = 1 << 8
    public static let shift: UInt32 = 1 << 9
    public static let option: UInt32 = 1 << 11
    public static let control: UInt32 = 1 << 12

    public var keyCode: UInt32
    public var modifiers: UInt32

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// A global shortcut needs Command, Option or Control, so normal typing is never captured.
    public var isUsable: Bool {
        modifiers & (Self.command | Self.option | Self.control) != 0
    }

    /// For example `⌃⌥⌘R`.
    public var label: String {
        let marks: [(UInt32, String)] = [
            (Self.control, "⌃"), (Self.option, "⌥"), (Self.shift, "⇧"), (Self.command, "⌘")
        ]
        return marks.filter { modifiers & $0.0 != 0 }.map(\.1).joined() + keyName
    }

    private var keyName: String {
        Self.keyNames[keyCode] ?? "Key \(keyCode)"
    }

    private static let keyNames: [UInt32: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V", 11: "B",
        12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4",
        22: "6", 23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0", 30: "]", 31: "O",
        32: "U", 33: "[", 34: "I", 35: "P", 36: "Return", 37: "L", 38: "J", 39: "'", 40: "K",
        41: ";", 42: "\\", 43: ",", 44: "/", 45: "N", 46: "M", 47: ".", 48: "Tab", 49: "Space",
        50: "`", 51: "Delete", 96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9",
        103: "F11", 109: "F10", 111: "F12", 115: "Home", 116: "Page Up", 117: "Forward Delete",
        118: "F4", 119: "End", 120: "F2", 121: "Page Down", 122: "F1", 123: "←", 124: "→",
        125: "↓", 126: "↑"
    ]
}

/// J1–J8: everything a global shortcut can do.
public enum ShortcutAction: String, CaseIterable, Codable, Identifiable, Sendable {
    case toggleRecording
    case togglePauseRecording
    case toggleText
    case nextBullet
    case previousBullet
    case fasterText
    case slowerText
    case nextSection
    case previousSection
    case toggleTeleprompter
    case toggleClickThrough

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .toggleRecording: "Start or stop recording"
        case .togglePauseRecording: "Pause or resume recording"
        case .toggleText: "Play or pause text"
        case .nextBullet: "Next bullet"
        case .previousBullet: "Previous bullet"
        case .fasterText: "Faster text"
        case .slowerText: "Slower text"
        case .nextSection: "Next section"
        case .previousSection: "Previous section"
        case .toggleTeleprompter: "Show or hide teleprompter"
        case .toggleClickThrough: "Lock or unlock click-through"
        }
    }

    private var keyCode: UInt32 {
        switch self {
        case .toggleRecording: 15
        case .togglePauseRecording: 35
        case .toggleText: 49
        case .nextBullet: 125
        case .previousBullet: 126
        case .fasterText: 30
        case .slowerText: 33
        case .nextSection: 124
        case .previousSection: 123
        case .toggleTeleprompter: 4
        case .toggleClickThrough: 37
        }
    }

    /// Control+Option+Command, which avoids the clashes the original keys have.
    public var suggestedShortcut: Shortcut {
        Shortcut(keyCode: keyCode, modifiers: Shortcut.control | Shortcut.option | Shortcut.command)
    }

    /// The Option+Command keys from the original request.
    public var originalShortcut: Shortcut {
        Shortcut(keyCode: keyCode, modifiers: Shortcut.option | Shortcut.command)
    }
}

public enum ShortcutRules {
    /// Other actions in this app that use the same keys.
    public static func duplicates(
        of action: ShortcutAction, in shortcuts: [ShortcutAction: Shortcut]
    ) -> [ShortcutAction] {
        guard let mine = shortcuts[action] else { return [] }
        return ShortcutAction.allCases.filter { $0 != action && shortcuts[$0] == mine }
    }

    /// A few well known uses in other apps. This list cannot be complete.
    public static func commonClash(for shortcut: Shortcut) -> String? {
        guard shortcut.modifiers == Shortcut.option | Shortcut.command else { return nil }
        let uses: [UInt32: String] = [
            15: "Xcode run options and Safari reload",
            35: "Finder path bar and Xcode previews",
            125: "adding a cursor below in VS Code",
            126: "adding a cursor above in VS Code",
            123: "switching tabs",
            124: "switching tabs",
            33: "folding code in VS Code",
            30: "unfolding code in VS Code",
            4: "“Hide Others” in most apps",
            37: "Downloads in some apps",
            49: "the Finder search window"
        ]
        return uses[shortcut.keyCode]
    }
}
