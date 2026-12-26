import AppKit
import SwiftUI
import TeleprompterCore

/// Click it, then press the new keys. Escape cancels.
struct ShortcutField: View {
    let shortcut: Shortcut
    let label: String
    let onEditingChange: (Bool) -> Void
    let onChange: (Shortcut) -> Void

    @State private var isEditing = false
    @State private var monitor: Any?

    var body: some View {
        Button(isEditing ? "Press keys…" : shortcut.label) {
            isEditing ? stop() : start()
        }
        .buttonStyle(.theme(isEditing ? .primary : .secondary))
        .frame(width: Theme.Layout.shortcutFieldWidth)
        .accessibilityLabel("Shortcut for \(label)")
        .accessibilityValue(isEditing ? "Waiting for keys" : shortcut.label)
        .onDisappear { stop() }
    }

    private func start() {
        isEditing = true
        // Global shortcuts are released, so the new keys reach this window.
        onEditingChange(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let escape: UInt16 = 53
            if event.keyCode == escape {
                stop()
                return nil
            }
            let flags = event.modifierFlags
            var modifiers: UInt32 = 0
            if flags.contains(.command) { modifiers |= Shortcut.command }
            if flags.contains(.option) { modifiers |= Shortcut.option }
            if flags.contains(.control) { modifiers |= Shortcut.control }
            if flags.contains(.shift) { modifiers |= Shortcut.shift }
            let new = Shortcut(keyCode: UInt32(event.keyCode), modifiers: modifiers)
            // Keep waiting until there is Command, Option or Control.
            if new.isUsable {
                stop()
                onChange(new)
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if isEditing {
            isEditing = false
            onEditingChange(false)
        }
    }
}
