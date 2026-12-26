import Foundation

/// A topic together with the folder it lives in.
public struct StoredTopic: Equatable, Sendable {
    public var topic: Topic
    public let folder: URL

    public var takesFolder: URL { folder.appending(path: "takes", directoryHint: .isDirectory) }
    public var finalFolder: URL { folder.appending(path: "final", directoryHint: .isDirectory) }
    public var dataFile: URL { folder.appending(path: "topic.json") }
    public var backupFile: URL { folder.appending(path: "topic.backup.json") }
    public var outlineFile: URL { folder.appending(path: "outline.md") }

    public init(topic: Topic, folder: URL) {
        self.topic = topic
        self.folder = folder
    }

    public func url(for take: Take) -> URL {
        takesFolder.appending(path: take.fileName)
    }
}

public enum TopicStoreError: Error, Equatable, LocalizedError {
    case unreadable(folder: String, hasBackup: Bool)
    case newerVersion(folder: String)
    case recordingInProgress
    case unknownSection
    case unknownTake
    case replaceFailed(edited: String)

    public var errorDescription: String? {
        switch self {
        case let .unreadable(folder, hasBackup):
            "The topic file in “\(folder)” can’t be read, so nothing was changed."
                + (hasBackup ? " A backup named topic.backup.json is in the same folder." : "")
        case let .newerVersion(folder):
            "“\(folder)” was saved by a newer version of this app, so nothing was changed."
        case .recordingInProgress:
            "This topic has an unfinished recording."
        case .unknownSection:
            "That section no longer exists."
        case .unknownTake:
            "That take no longer exists."
        case let .replaceFailed(edited):
            "The old video is in the Trash, and the new one is in the takes folder as “\(edited)”."
        }
    }
}

/// What did not match when the topic was compared with the disk.
public struct ReconcileReport: Equatable, Sendable {
    public var missingTakeIDs: [Take.ID] = []
    /// Videos in `takes/` that the topic does not know about. They are listed, never deleted.
    public var unknownFiles: [String] = []
    /// Takes that were still recording, so the app stopped unexpectedly.
    public var interruptedTakeIDs: [Take.ID] = []
}

/// Creates, loads and saves topics. This is the only code that writes `topic.json`.
public struct TopicStore: Sendable {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    private var files: FileManager { .default }

    // MARK: - Create, load, save

    /// A2, A6: every topic gets a new folder of its own.
    public func createTopic(named name: String) throws -> StoredTopic {
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        let folderName = FileNaming.unused(
            FileNaming.folderName(for: name), separator: " ", among: contents(of: root)
        )
        let folder = root.appending(path: folderName, directoryHint: .isDirectory)
        // Fails, instead of reusing the folder, if something created it in the meantime.
        try files.createDirectory(at: folder, withIntermediateDirectories: false)

        let stored = StoredTopic(topic: Topic(name: displayName(name)), folder: folder)
        try files.createDirectory(at: stored.takesFolder, withIntermediateDirectories: false)
        try files.createDirectory(at: stored.finalFolder, withIntermediateDirectories: false)
        try save(stored)
        return stored
    }

    public func load(folder: URL) throws -> StoredTopic {
        let stored = StoredTopic(topic: Topic(name: ""), folder: folder)
        let hasBackup = files.fileExists(atPath: stored.backupFile.path)
        guard let data = try? Data(contentsOf: stored.dataFile) else {
            throw TopicStoreError.unreadable(folder: folder.lastPathComponent, hasBackup: hasBackup)
        }
        if let header = try? Self.decoder.decode(SchemaHeader.self, from: data),
           header.schemaVersion > Topic.currentSchemaVersion {
            throw TopicStoreError.newerVersion(folder: folder.lastPathComponent)
        }
        guard let topic = try? Self.decoder.decode(Topic.self, from: data) else {
            throw TopicStoreError.unreadable(folder: folder.lastPathComponent, hasBackup: hasBackup)
        }
        return StoredTopic(topic: topic, folder: folder)
    }

    /// Saves in one atomic step and keeps one backup. A file that can't be read is never overwritten.
    public func save(_ stored: StoredTopic) throws {
        if files.fileExists(atPath: stored.dataFile.path) {
            _ = try load(folder: stored.folder)
            try Data(contentsOf: stored.dataFile).write(to: stored.backupFile, options: .atomic)
        }
        try Self.encoder.encode(stored.topic).write(to: stored.dataFile, options: .atomic)
        try Data(Outline.markdown(for: stored.topic).utf8).write(to: stored.outlineFile, options: .atomic)
    }

    /// A4: every folder under the save folder that holds a topic.
    public func topicFolders() -> [URL] {
        contents(of: root)
            .map { root.appending(path: $0, directoryHint: .isDirectory) }
            .filter { files.fileExists(atPath: $0.appending(path: "topic.json").path) }
    }

    /// A1: renames the topic and its folder. It never merges into another folder.
    public func rename(_ stored: StoredTopic, to newName: String) throws -> StoredTopic {
        guard !stored.topic.takes.contains(where: { $0.status == .recording }) else {
            throw TopicStoreError.recordingInProgress
        }
        let parent = stored.folder.deletingLastPathComponent()
        let oldFolderName = stored.folder.lastPathComponent
        let others = contents(of: parent).filter {
            FileNaming.comparisonKey($0) != FileNaming.comparisonKey(oldFolderName)
        }
        let folderName = FileNaming.unused(FileNaming.folderName(for: newName), separator: " ", among: others)

        var renamed = stored.topic
        renamed.name = displayName(newName)
        renamed.updatedAt = .now

        // Save first, so a problem with topic.json stops us before the folder moves.
        try save(StoredTopic(topic: renamed, folder: stored.folder))

        let newFolder = parent.appending(path: folderName, directoryHint: .isDirectory)
        if folderName != oldFolderName {
            if FileNaming.comparisonKey(folderName) == FileNaming.comparisonKey(oldFolderName) {
                // Only the capitals changed. The disk sees one name, so go through a temporary one.
                let temporary = parent.appending(path: ".rename-\(UUID().uuidString)")
                try files.moveItem(at: stored.folder, to: temporary)
                try files.moveItem(at: temporary, to: newFolder)
            } else {
                try files.moveItem(at: stored.folder, to: newFolder)
            }
        }
        return StoredTopic(topic: renamed, folder: newFolder)
    }

    // MARK: - Takes

    /// Reserves a take number and file name and saves them **before** recording starts.
    public func reserveTake(
        in stored: StoredTopic,
        sectionID: TopicSection.ID,
        details: Take.Details = Take.Details()
    ) throws -> (stored: StoredTopic, take: Take, url: URL) {
        var updated = stored
        guard let section = updated.topic.section(sectionID), !section.isDeleted,
              let position = updated.topic.position(of: sectionID)
        else { throw TopicStoreError.unknownSection }

        try files.createDirectory(at: stored.takesFolder, withIntermediateDirectories: true)
        let onDisk = contents(of: stored.takesFolder)
        // Also look at the disk, in case an older backup of topic.json was restored.
        let highestOnDisk = onDisk.compactMap { FileNaming.takeNumber(inFileName: $0, title: section.title) }.max()
        let number = max(section.nextTakeNumber, (highestOnDisk ?? 0) + 1)
        let fileName = FileNaming.unused(
            FileNaming.takeFileName(position: position, title: section.title, takeNumber: number),
            separator: "-",
            among: onDisk + updated.topic.takes.map(\.fileName)
        )
        let take = Take(
            sectionID: sectionID, number: number, fileName: fileName,
            titleAtRecording: section.title, positionAtRecording: position, details: details
        )
        updated.topic.takes.append(take)
        updated.topic.updateSection(sectionID) { $0.nextTakeNumber = number + 1 }
        updated.topic.updatedAt = .now
        try save(updated)
        return (updated, take, updated.url(for: take))
    }

    /// Renames a take and its video file, so you can find it in Finder.
    /// An empty name goes back to "Take 3" and keeps the file name. It never overwrites a file.
    public func renameTake(in stored: StoredTopic, takeID: Take.ID, to newName: String) throws -> StoredTopic {
        guard let take = stored.topic.takes.first(where: { $0.id == takeID }) else {
            throw TopicStoreError.unknownTake
        }
        guard take.status != .recording else { throw TopicStoreError.recordingInProgress }

        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        let oldURL = stored.url(for: take)
        let hasFile = !take.isMissing && files.fileExists(atPath: oldURL.path)
        var fileName = take.fileName
        if !name.isEmpty && hasFile {
            let ownKey = FileNaming.comparisonKey(take.fileName)
            let others = (contents(of: stored.takesFolder) + stored.topic.takes.map(\.fileName))
                .filter { FileNaming.comparisonKey($0) != ownKey }
            fileName = FileNaming.unused(FileNaming.customTakeFileName(for: name), separator: "-", among: others)
        }

        var updated = stored
        updated.topic.updateTake(takeID) {
            $0.name = name.isEmpty ? nil : name
            $0.fileName = fileName
        }
        updated.topic.updatedAt = .now
        let newURL = stored.takesFolder.appending(path: fileName)

        let moves = fileName != take.fileName
        if moves { try move(oldURL, to: newURL) }
        do {
            try save(updated)
        } catch {
            if moves { try? move(newURL, to: oldURL) }
            throw error
        }
        return updated
    }

    /// Puts an edited video in a take's place. The take keeps its number, name, file name and
    /// best mark. The old video goes to `trash`, so you can get it back. The screen asks first.
    public func replaceTakeFile(
        in stored: StoredTopic, takeID: Take.ID, with edited: URL, details: Take.Details,
        trash: (URL) throws -> Void
    ) throws -> StoredTopic {
        guard let take = stored.topic.takes.first(where: { $0.id == takeID }) else {
            throw TopicStoreError.unknownTake
        }
        guard take.status != .recording else { throw TopicStoreError.recordingInProgress }
        let original = stored.url(for: take)
        // Never trash the old video unless both files are really there.
        guard files.fileExists(atPath: original.path), files.fileExists(atPath: edited.path) else {
            throw CocoaError(.fileNoSuchFile)
        }

        var updated = stored
        updated.topic.updateTake(takeID) {
            $0.details = details
            $0.status = .complete
        }
        updated.topic.updatedAt = .now

        try trash(original)
        do {
            try files.moveItem(at: edited, to: original)
        } catch {
            throw TopicStoreError.replaceFailed(edited: edited.lastPathComponent)
        }
        try save(updated)
        return updated
    }

    /// H7: the new recording takes the place of the take you are redoing, which keeps its number,
    /// name, file name and best mark. The old video goes to `trash`, so you can get it back.
    /// Until this succeeds, both takes and both files are there.
    public func finishRetake(
        in stored: StoredTopic, newTakeID: Take.ID, replacing oldTakeID: Take.ID,
        trash: (URL) throws -> Void
    ) throws -> StoredTopic {
        guard let new = stored.topic.takes.first(where: { $0.id == newTakeID }),
              let old = stored.topic.takes.first(where: { $0.id == oldTakeID }),
              newTakeID != oldTakeID, new.sectionID == old.sectionID
        else { throw TopicStoreError.unknownTake }
        guard new.status != .recording, old.status != .recording else { throw TopicStoreError.recordingInProgress }
        let newURL = stored.url(for: new)
        let oldURL = stored.url(for: old)
        // Never trash the old video unless the new one is really there.
        guard files.fileExists(atPath: newURL.path) else { throw CocoaError(.fileNoSuchFile) }

        var updated = stored
        updated.topic.updateTake(oldTakeID) {
            $0.details = new.details
            $0.status = new.status
            $0.createdAt = new.createdAt
            $0.isMissing = false
        }
        updated.topic.removeTake(newTakeID)
        updated.topic.returnTakeNumber(of: new)
        updated.topic.updatedAt = .now

        // You may have deleted the old file yourself.
        if files.fileExists(atPath: oldURL.path) { try trash(oldURL) }
        do {
            try files.moveItem(at: newURL, to: oldURL)
        } catch {
            throw TopicStoreError.replaceFailed(edited: newURL.lastPathComponent)
        }
        do {
            try save(updated)
        } catch {
            // The saved topic still lists the new take under its own file name.
            try? files.moveItem(at: oldURL, to: newURL)
            throw error
        }
        return updated
    }

    /// `moveItem` fails instead of replacing a file that is already there.
    private func move(_ source: URL, to target: URL) throws {
        if FileNaming.comparisonKey(source.lastPathComponent) == FileNaming.comparisonKey(target.lastPathComponent) {
            // Only the capitals changed. The disk sees one name, so go through a temporary one.
            let temporary = source.deletingLastPathComponent().appending(path: ".rename-\(UUID().uuidString).mov")
            try files.moveItem(at: source, to: temporary)
            try files.moveItem(at: temporary, to: target)
        } else {
            try files.moveItem(at: source, to: target)
        }
    }

    /// Compares the topic with the disk. It never deletes anything, and does not save.
    public func reconcile(_ stored: StoredTopic) -> (stored: StoredTopic, report: ReconcileReport) {
        var updated = stored
        var report = ReconcileReport()
        let onDisk = contents(of: stored.takesFolder).filter { $0.lowercased().hasSuffix(".mov") }
        let onDiskKeys = Set(onDisk.map(FileNaming.comparisonKey))

        for index in updated.topic.takes.indices {
            let take = updated.topic.takes[index]
            let isMissing = !onDiskKeys.contains(FileNaming.comparisonKey(take.fileName))
            updated.topic.takes[index].isMissing = isMissing
            if isMissing { report.missingTakeIDs.append(take.id) }
            if take.status == .recording { report.interruptedTakeIDs.append(take.id) }
        }
        let known = Set(updated.topic.takes.map { FileNaming.comparisonKey($0.fileName) })
        report.unknownFiles = onDisk.filter { !known.contains(FileNaming.comparisonKey($0)) }.sorted()
        return (updated, report)
    }

    // MARK: - Helpers

    private func contents(of folder: URL) -> [String] {
        (try? files.contentsOfDirectory(atPath: folder.path)) ?? []
    }

    private func displayName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled topic" : trimmed
    }

    private struct SchemaHeader: Decodable { let schemaVersion: Int }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
