import Foundation

/// D1, D2: bullets that stay still, or text that scrolls.
public enum ScrollMode: String, Codable, CaseIterable, Sendable {
    case still, moving
}

public enum PrompterColor: String, Codable, CaseIterable, Sendable {
    case white, yellow, green, cyan
}

/// K6
public enum PreviewShape: String, Codable, CaseIterable, Sendable {
    case rounded, square, circle
}

/// E7
public enum FramingGuides: String, Codable, CaseIterable, Sendable {
    case none, vertical, wide, both

    /// Width ÷ height of each guide to draw.
    public var aspects: [Double] {
        switch self {
        case .none: []
        case .vertical: [9.0 / 16.0]
        case .wide: [16.0 / 9.0]
        case .both: [9.0 / 16.0, 16.0 / 9.0]
        }
    }
}

public struct PrompterSettings: Codable, Equatable, Sendable {
    public static let textSizes = 16.0...64.0
    public static let lineSpacings = 0.0...32.0
    public static let speeds = 10.0...160.0
    public static let speedStep = 5.0
    public static let startDelays = 0.0...10.0
    public static let startDelayStep = 0.5

    public var textSize = 26.0
    public var lineSpacing = 10.0
    public var textColor = PrompterColor.white
    /// 0 is clear, 1 is solid. Text stays fully visible either way (C7).
    public var backgroundOpacity = 1.0
    public var scrollMode = ScrollMode.still
    /// Points per second.
    public var speed = 40.0
    public var startsAfterCountdown = true
    /// Seconds the first line stays still before the text moves.
    public var startDelay = 2.0
    public var isFreeMode = false
    public var notchWidth = 520.0
    public var notchHeight = 200.0

    public init() {}
}

/// Your choices that are not part of one topic.
public struct AppSettings: Codable, Equatable, Sendable {
    public static let countdownChoices = [0, 3, 5, 10]
    public static let recentLimit = 20

    /// `nil` means the default folder.
    public var saveFolderPath: String?
    public var countdownSeconds = 3
    public var lastCameraID: String?
    public var lastMicrophoneID: String?
    /// The resolution you picked for each camera. "automatic" lets macOS choose.
    public var formatByCamera: [String: String] = [:]
    public var useLosslessAudio = false

    public var recentTopicPaths: [String] = []
    public var lastOpenTopicPath: String?

    public var mirrorsPreview = true
    public var framingGuides = FramingGuides.none
    public var previewShape = PreviewShape.rounded
    public var locksPreviewToPrompter = false

    public var prompter = PrompterSettings()
    /// Only the shortcuts you changed, keyed by action name.
    public var customShortcuts: [String: Shortcut] = [:]

    /// C10: panel places, keyed by screen.
    public var prompterFrames: [String: SavedPanelFrame] = [:]
    public var previewFrames: [String: SavedPanelFrame] = [:]
    public var lastPrompterScreen: String?
    public var lastPreviewScreen: String?

    public init() {}

    public var saveFolder: URL {
        saveFolderPath.map { URL(filePath: $0, directoryHint: .isDirectory) } ?? AppInfo.defaultSaveFolder
    }

    public var shortcuts: [ShortcutAction: Shortcut] {
        Dictionary(uniqueKeysWithValues: ShortcutAction.allCases.map {
            ($0, customShortcuts[$0.rawValue] ?? $0.suggestedShortcut)
        })
    }

    public mutating func rememberTopic(_ path: String) {
        recentTopicPaths.removeAll { $0 == path }
        recentTopicPaths.insert(path, at: 0)
        recentTopicPaths = Array(recentTopicPaths.prefix(Self.recentLimit))
        lastOpenTopicPath = path
    }

    /// Missing keys keep their default, so adding a setting later never resets the others.
    public static func decode(_ data: Data) throws -> AppSettings {
        let defaults = try JSONSerialization.jsonObject(with: JSONEncoder().encode(AppSettings()))
        let stored = try JSONSerialization.jsonObject(with: data)
        let merged = try JSONSerialization.data(withJSONObject: merge(stored, onto: defaults))
        var settings = try JSONDecoder().decode(AppSettings.self, from: merged)
        if !countdownChoices.contains(settings.countdownSeconds) {
            settings.countdownSeconds = AppSettings().countdownSeconds
        }
        return settings
    }

    private static func merge(_ stored: Any, onto defaults: Any) -> Any {
        guard let stored = stored as? [String: Any], var result = defaults as? [String: Any] else {
            return stored
        }
        for (key, value) in stored {
            result[key] = result[key].map { merge(value, onto: $0) } ?? value
        }
        return result
    }
}
