import Observation
import TeleprompterCore

/// Global shortcuts that work while another app is in front (J).
protocol HotkeyServicing: AnyObject, Observable {
    /// Actions whose shortcut macOS refused to register.
    var failedActions: Set<ShortcutAction> { get }
    var registeredActions: Set<ShortcutAction> { get }
    /// The last shortcut pressed, used by the "Test" button.
    var lastPressed: ShortcutAction? { get }
    /// While testing, presses are only noted and nothing else happens.
    var isTesting: Bool { get set }
    var onPress: ((ShortcutAction) -> Void)? { get set }

    /// Registers these shortcuts, or releases them all when `isActive` is false.
    func apply(_ shortcuts: [ShortcutAction: Shortcut], isActive: Bool)
}
