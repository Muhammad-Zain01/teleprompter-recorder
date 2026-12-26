import Observation
import TeleprompterCore

/// The one live copy of your settings. Every change is saved at once.
@Observable
final class SettingsModel {
    var value: AppSettings {
        didSet {
            if value != oldValue { store.save(value) }
        }
    }

    @ObservationIgnored private let store: SettingsStore

    init(store: SettingsStore) {
        self.store = store
        self.value = store.load()
    }
}
