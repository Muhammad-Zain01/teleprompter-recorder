import Foundation
import Observation
import TeleprompterCore

/// One line in the topic list.
struct TopicSummary: Identifiable, Equatable {
    let folder: URL
    let name: String
    let sectionCount: Int
    let takeCount: Int
    let updatedAt: Date
    /// Set when the topic file can't be read. The folder is left untouched.
    let problem: String?

    var id: String { folder.path }
}

enum LibraryError: LocalizedError {
    case noTopic
    case busy
    case notEnoughSpace

    var errorDescription: String? {
        switch self {
        case .noTopic: "No topic is open."
        case .busy: "Stop the recording first."
        case .notEnoughSpace: "There is not enough free space for the export."
        }
    }
}

/// The topics you have, the one that is open, and saving it (A, B).
@Observable
final class TopicLibrary {
    private(set) var summaries: [TopicSummary] = []
    private(set) var current: StoredTopic?
    var selectedSectionID: TopicSection.ID? {
        didSet {
            if selectedSectionID != oldValue { onSelectionChange?() }
        }
    }
    /// Videos in `takes/` that no take knows about.
    private(set) var unknownFiles: [String] = []
    private(set) var hasUnsavedChanges = false
    private(set) var isExporting = false
    var notice: String?

    @ObservationIgnored var onSelectionChange: (() -> Void)?
    /// True while recording. The open topic must not change then.
    @ObservationIgnored var isLocked: () -> Bool = { false }
    @ObservationIgnored var onError: (any Error, String) -> Void = { _, _ in }

    private let settings: SettingsModel
    private let system: any SystemServicing
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var hasReportedSaveError = false

    private static let saveDelay = Duration.milliseconds(600)

    init(settings: SettingsModel, system: any SystemServicing) {
        self.settings = settings
        self.system = system
    }

    var topic: Topic? { current?.topic }

    var selectedSection: TopicSection? {
        guard let id = selectedSectionID, let section = topic?.section(id), !section.isDeleted else { return nil }
        return section
    }

    private var store: TopicStore { TopicStore(root: settings.value.saveFolder) }

    // MARK: - Topic list (A1, A4)

    /// Recent topics first, then any others in the save folder.
    func refresh() {
        let recent = settings.value.recentTopicPaths
            .map { URL(filePath: $0, directoryHint: .isDirectory) }
            .filter { FileManager.default.fileExists(atPath: $0.appending(path: "topic.json").path) }
        let recentPaths = Set(recent.map(\.path))
        let others = store.topicFolders().filter { !recentPaths.contains($0.path) }

        summaries = recent.map(summary) + others.map(summary).sorted { $0.updatedAt > $1.updatedAt }
    }

    private func summary(_ folder: URL) -> TopicSummary {
        do {
            let topic = try store.load(folder: folder).topic
            return TopicSummary(
                folder: folder, name: topic.name, sectionCount: topic.activeSections.count,
                takeCount: topic.takes.count, updatedAt: topic.updatedAt, problem: nil
            )
        } catch {
            return TopicSummary(
                folder: folder, name: folder.lastPathComponent, sectionCount: 0,
                takeCount: 0, updatedAt: .distantPast, problem: error.localizedDescription
            )
        }
    }

    // MARK: - Open, create, rename, close

    @discardableResult
    func create(named name: String) async -> Bool {
        guard canLeaveCurrent() else { return false }
        do {
            let stored = try store.createTopic(named: name)
            return await open(stored.folder)
        } catch {
            onError(error, "The topic could not be created")
            return false
        }
    }

    @discardableResult
    func open(_ folder: URL) async -> Bool {
        if current?.folder.path == folder.path { return true }
        guard canLeaveCurrent() else { return false }
        do {
            var (stored, report) = store.reconcile(try store.load(folder: folder))
            var changed = stored.topic != (try store.load(folder: folder)).topic

            // H11: settle takes that were still recording when the app last stopped.
            if !report.interruptedTakeIDs.isEmpty {
                let recovery = await TakeCompletion.recoverInterrupted(stored)
                stored = recovery.stored
                changed = true
                notice = recoveryMessage(recovery.recovered)
            }
            if changed { try store.save(stored) }

            current = stored
            unknownFiles = report.unknownFiles
            hasUnsavedChanges = false
            selectedSectionID = stored.topic.activeSections.first?.id
            onSelectionChange?()
            settings.value.rememberTopic(stored.folder.path)
            refresh()
            return true
        } catch {
            onError(error, "The topic could not be opened")
            refresh()
            return false
        }
    }

    /// Opens the topic you had open last time.
    func reopenLast() async {
        refresh()
        guard current == nil, let path = settings.value.lastOpenTopicPath,
              FileManager.default.fileExists(atPath: path)
        else { return }
        await open(URL(filePath: path, directoryHint: .isDirectory))
    }

    func close() {
        guard canLeaveCurrent() else { return }
        current = nil
        selectedSectionID = nil
        unknownFiles = []
        notice = nil
        settings.value.lastOpenTopicPath = nil
        refresh()
    }

    /// Saves before switching. If saving fails, we stay, so nothing is lost.
    private func canLeaveCurrent() -> Bool {
        if isLocked() {
            onError(LibraryError.busy, "The topic can't change now")
            return false
        }
        return saveNow()
    }

    func rename(to name: String) {
        guard let stored = current, canLeaveCurrent() else { return }
        do {
            let renamed = try store.rename(current ?? stored, to: name)
            current = renamed
            settings.value.recentTopicPaths.removeAll { $0 == stored.folder.path }
            settings.value.rememberTopic(renamed.folder.path)
            onSelectionChange?()
            refresh()
        } catch {
            onError(error, "The topic could not be renamed")
        }
    }

    private func recoveryMessage(_ takes: [Take]) -> String {
        let recovered = takes.filter { $0.status == .recovered }.map(\.fileName)
        let failed = takes.filter { $0.status == .failed }.map(\.fileName)
        var parts: [String] = []
        if !recovered.isEmpty {
            parts.append("Recovered after the app stopped unexpectedly: \(recovered.joined(separator: ", ")). "
                + "Play it, because the last few seconds may be missing.")
        }
        if !failed.isEmpty {
            parts.append("Could not recover: \(failed.joined(separator: ", ")). Any file was kept.")
        }
        return parts.joined(separator: " ")
    }

    // MARK: - Editing and auto-save (B1, B2, B4)

    func edit(_ change: (inout Topic) -> Void) {
        guard var stored = current else { return }
        let before = stored.topic
        change(&stored.topic)
        guard stored.topic != before else { return }
        stored.topic.updatedAt = .now
        current = stored
        hasUnsavedChanges = true
        scheduleSave()
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: Self.saveDelay)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    /// Returns `false` if there were changes that could not be saved.
    @discardableResult
    func saveNow() -> Bool {
        saveTask?.cancel()
        guard hasUnsavedChanges, let current else { return true }
        do {
            try store.save(current)
            hasUnsavedChanges = false
            hasReportedSaveError = false
            return true
        } catch {
            if !hasReportedSaveError {
                hasReportedSaveError = true
                onError(error, "Your changes are not saved yet")
            }
            return false
        }
    }

    /// J6: while recording, the chosen section stays the same.
    func select(_ id: TopicSection.ID) {
        guard !isLocked() else { return }
        selectedSectionID = id
    }

    func addSection() {
        var added: TopicSection.ID?
        edit { added = $0.addSection(title: "New section").id }
        if let added { select(added) }
    }

    /// B3
    func addSections(from parsed: [Outline.ParsedSection]) {
        var first: TopicSection.ID?
        edit { topic in
            for item in parsed {
                let section = topic.addSection(title: item.title, body: item.body)
                first = first ?? section.id
            }
        }
        if let first { select(first) }
    }

    func deleteSection(_ id: TopicSection.ID) {
        if isLocked() && id == selectedSectionID { return }
        let neighbor = topic?.section(after: id, by: 1) ?? topic?.section(after: id, by: -1)
        edit { $0.deleteSection(id) }
        if selectedSectionID == id { selectedSectionID = neighbor?.id }
    }

    func restoreSection(_ id: TopicSection.ID) {
        edit { $0.restoreSection(id) }
        select(id)
    }

    // MARK: - Takes (H1, H7, I)

    /// Saves the take number before recording starts.
    func reserveTake(sectionID: TopicSection.ID, details: Take.Details) throws -> (take: Take, url: URL) {
        saveTask?.cancel()
        guard let current else { throw LibraryError.noTopic }
        let reserved = try store.reserveTake(in: current, sectionID: sectionID, details: details)
        self.current = reserved.stored
        hasUnsavedChanges = false
        return (reserved.take, reserved.url)
    }

    func settleTake(_ id: Take.ID, result: TakeCompletion.Result) {
        edit { topic in
            switch result {
            case let .keep(status, details):
                topic.updateTake(id) {
                    $0.status = status
                    $0.details = details
                    $0.isMissing = false
                }
            case .nothingRecorded:
                // No file exists, so there is nothing to list. The number stays used.
                topic.removeTake(id)
            }
        }
        saveNow()
    }

    /// H7: a finished retake takes the old take's place. The old video goes to the Trash.
    /// Returns `false`, and keeps both, if that did not work.
    @discardableResult
    func finishRetake(_ newID: Take.ID, replacing oldID: Take.ID) -> Bool {
        guard saveNow(), let stored = current else { return false }
        do {
            current = try store.finishRetake(
                in: stored, newTakeID: newID, replacing: oldID, trash: { try system.moveToTrash($0) }
            )
            hasUnsavedChanges = false
            return true
        } catch {
            onError(error, "The retake was saved as a separate take")
            return false
        }
    }

    /// Drops a try you stopped to start over. Its file goes to the Trash.
    func discardTry(_ id: Take.ID) {
        guard let take = topic?.takes.first(where: { $0.id == id }) else { return }
        deleteTake(take)
        guard topic?.takes.contains(where: { $0.id == id }) == false else { return }
        edit { $0.returnTakeNumber(of: take) }
        saveNow()
    }

    func setBestTake(_ takeID: Take.ID?, for sectionID: TopicSection.ID) {
        edit { $0.setBestTake(takeID, for: sectionID) }
        saveNow()
    }

    /// I4: the screen asks you first. The file goes to the Trash, never straight to deletion.
    func deleteTake(_ take: Take) {
        guard let current, take.status != .recording else { return }
        let url = current.url(for: take)
        if FileManager.default.fileExists(atPath: url.path) {
            do {
                try system.moveToTrash(url)
            } catch {
                onError(error, "The video could not be moved to the Trash, so it was kept")
                return
            }
        }
        edit { $0.removeTake(take.id) }
        saveNow()
    }

    /// Renames the take and its file. Not while that take is recording.
    func renameTake(_ take: Take, to name: String) {
        guard let stored = current, saveNow() else { return }
        do {
            current = try store.renameTake(in: stored, takeID: take.id, to: name)
            hasUnsavedChanges = false
        } catch {
            onError(error, "The take could not be renamed")
        }
    }

    /// Replaces a take's video with just the parts you keep. The screen asks you first, and
    /// the old video goes to the Trash. Nothing is replaced unless the new video is good.
    @discardableResult
    func replaceTake(_ take: Take, keeping spans: [TimeSpan]) async -> Bool {
        guard !isLocked(), saveNow(), let stored = current, take.isUsable, !spans.isEmpty else { return false }
        let source = stored.url(for: take)
        let edited = stored.takesFolder.appending(path: ".edit-\(UUID().uuidString).mov")
        do {
            let size = try? FileManager.default.attributesOfItem(atPath: source.path)[.size] as? Int64
            if let free = system.freeSpaceBytes(at: stored.folder), free < (size ?? 0) {
                throw LibraryError.notEnoughSpace
            }
            try await ClipExporter.export(from: source, to: edited, keeping: spans)

            // Check the new video before touching the old one.
            let wanted = spans.reduce(0) { $0 + $1.length }
            guard case let .keep(.complete, details) = await TakeCompletion.result(
                      file: edited, endedNormally: true, details: take.details
                  ),
                  abs((details.durationSeconds ?? 0) - wanted) < 0.5
            else { throw ClipExportError.failed }

            guard saveNow(), let latest = current, latest.folder == stored.folder else {
                throw ClipExportError.failed
            }
            current = try store.replaceTakeFile(
                in: latest, takeID: take.id, with: edited, details: details,
                trash: { try system.moveToTrash($0) }
            )
            hasUnsavedChanges = false
            return true
        } catch let error as TopicStoreError {
            onError(error, "The take could not be replaced")
        } catch {
            // The original was not touched. The half-made copy is only ours, so remove it.
            if FileManager.default.fileExists(atPath: source.path) {
                try? FileManager.default.removeItem(at: edited)
            }
            onError(error, "The take was not changed")
        }
        return false
    }

    // MARK: - Export (I5–I8)

    func exportBestTakes() async -> URL? {
        guard !isExporting, saveNow(), let snapshot = current else { return nil }
        isExporting = true
        defer { isExporting = false }

        let store = store
        do {
            let needed = ExportPlan(topic: snapshot.topic).items.reduce(Int64(0)) { total, item in
                let path = snapshot.takesFolder.appending(path: item.sourceFileName).path
                let size = try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int64
                return total + (size ?? 0)
            }
            if let free = system.freeSpaceBytes(at: snapshot.folder), free < needed {
                throw LibraryError.notEnoughSpace
            }
            // Copying can take a while on an external drive, so it runs in the background.
            let result = try await Task.detached {
                try Exporter().export(snapshot, using: store)
            }.value

            // Keep any edits made during the copy; only the export number changed.
            guard current?.folder == snapshot.folder else { return result.folder }
            edit { $0.nextExportNumber = result.stored.topic.nextExportNumber }
            saveNow()
            return result.folder
        } catch {
            onError(error, "The export did not finish")
            return nil
        }
    }

    // MARK: - Save folder (A3)

    func changeSaveFolder(to folder: URL?) {
        guard !isLocked() else { return }
        settings.value.saveFolderPath = folder?.path
        refresh()
    }
}
