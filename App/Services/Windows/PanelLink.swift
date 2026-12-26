import AppKit

/// E4: keeps the camera preview and teleprompter together, so they move as one.
final class PanelLink {
    private let prompter: TeleprompterWindowController
    private let camera: CameraPanelController
    private let settings: SettingsModel
    /// The camera panel's position measured from the teleprompter's.
    private var offset: CGSize?

    init(prompter: TeleprompterWindowController, camera: CameraPanelController, settings: SettingsModel) {
        self.prompter = prompter
        self.camera = camera
        self.settings = settings
        prompter.onMove = { [weak self] in self?.prompterMoved() }
        camera.onMove = { [weak self] in self?.cameraMoved() }
    }

    var isOn: Bool { settings.value.locksPreviewToPrompter }

    func setOn(_ isOn: Bool) {
        settings.value.locksPreviewToPrompter = isOn
        offset = nil
        if isOn { rememberOffset() }
    }

    private func rememberOffset() {
        guard prompter.isVisible, camera.isVisible,
              let first = prompter.panel?.frame, let second = camera.panel?.frame
        else { return }
        offset = CGSize(width: second.minX - first.minX, height: second.maxY - first.maxY)
    }

    // The offset is measured between the top edges, so resizing keeps the gap steady.

    private func prompterMoved() {
        guard isOn, let first = prompter.panel?.frame, let second = camera.panel?.frame else { return }
        guard let offset else { return rememberOffset() }
        camera.move(to: CGPoint(
            x: first.minX + offset.width,
            y: first.maxY + offset.height - second.height
        ))
    }

    private func cameraMoved() {
        guard isOn, let first = prompter.panel?.frame, let second = camera.panel?.frame else { return }
        guard let offset else { return rememberOffset() }
        prompter.move(to: CGPoint(
            x: second.minX - offset.width,
            y: second.maxY - offset.height - first.height
        ))
    }
}
