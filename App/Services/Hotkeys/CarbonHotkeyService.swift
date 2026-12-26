import Carbon.HIToolbox
import Observation
import TeleprompterCore

/// Registers global shortcuts with macOS. This needs no Accessibility permission.
@Observable
final class CarbonHotkeyService: HotkeyServicing {
    private(set) var failedActions: Set<ShortcutAction> = []
    private(set) var registeredActions: Set<ShortcutAction> = []
    private(set) var lastPressed: ShortcutAction?
    var isTesting = false {
        didSet { if isTesting { lastPressed = nil } }
    }

    @ObservationIgnored var onPress: ((ShortcutAction) -> Void)?
    @ObservationIgnored private var references: [EventHotKeyRef] = []
    @ObservationIgnored private var handler: EventHandlerRef?
    @ObservationIgnored private var applied: ([ShortcutAction: Shortcut], Bool)?

    /// Marks our shortcuts, so they are not confused with others.
    fileprivate static let signature: OSType = 0x5450_5243 // "TPRC"

    func apply(_ shortcuts: [ShortcutAction: Shortcut], isActive: Bool) {
        if let applied, applied.0 == shortcuts, applied.1 == isActive { return }
        applied = (shortcuts, isActive)
        unregisterAll()
        guard isActive else { return }
        installHandler()

        var failed: Set<ShortcutAction> = []
        var registered: Set<ShortcutAction> = []
        for (index, action) in ShortcutAction.allCases.enumerated() {
            guard let shortcut = shortcuts[action], shortcut.isUsable else {
                failed.insert(action)
                continue
            }
            var reference: EventHotKeyRef?
            let status = RegisterEventHotKey(
                shortcut.keyCode, shortcut.modifiers,
                EventHotKeyID(signature: Self.signature, id: UInt32(index)),
                GetApplicationEventTarget(), 0, &reference
            )
            if status == noErr, let reference {
                references.append(reference)
                registered.insert(action)
            } else {
                failed.insert(action)
                Log.app.error("Shortcut \(action.rawValue, privacy: .public) failed with \(status)")
            }
        }
        failedActions = failed
        registeredActions = registered
    }

    private func unregisterAll() {
        references.forEach { UnregisterEventHotKey($0) }
        references = []
        failedActions = []
        registeredActions = []
    }

    private func installHandler() {
        guard handler == nil else { return }
        var type = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)
        )
        InstallEventHandler(
            GetApplicationEventTarget(), handleHotKey, 1, &type,
            Unmanaged.passUnretained(self).toOpaque(), &handler
        )
    }

    fileprivate func pressed(index: Int) {
        guard ShortcutAction.allCases.indices.contains(index) else { return }
        let action = ShortcutAction.allCases[index]
        lastPressed = action
        if !isTesting { onPress?(action) }
    }
}

/// macOS calls this on the main thread when a shortcut is pressed.
/// The service lives as long as the app, so the pointer stays valid.
nonisolated private func handleHotKey(
    _ nextHandler: EventHandlerCallRef?, _ event: EventRef?, _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    var id = EventHotKeyID()
    let status = GetEventParameter(
        event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
        nil, MemoryLayout<EventHotKeyID>.size, nil, &id
    )
    guard status == noErr, let userData else { return status }
    let index = Int(id.id)
    let address = Int(bitPattern: userData)
    MainActor.assumeIsolated {
        guard let pointer = UnsafeMutableRawPointer(bitPattern: address) else { return }
        Unmanaged<CarbonHotkeyService>.fromOpaque(pointer).takeUnretainedValue().pressed(index: index)
    }
    return noErr
}
