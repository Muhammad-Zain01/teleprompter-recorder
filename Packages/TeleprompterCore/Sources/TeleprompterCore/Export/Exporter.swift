import Foundation

/// What "Export best takes" will do, worked out before any file is copied.
public struct ExportPlan: Equatable, Sendable {
    public struct Item: Equatable, Sendable {
        public let sectionID: TopicSection.ID
        public let takeID: Take.ID
        public let sourceFileName: String
        public let destinationFileName: String
    }

    public let items: [Item]
    /// I7: warn about these before exporting.
    public let sectionsWithoutBestTake: [TopicSection]

    /// Numbers follow the current section order. A skipped section keeps its number free.
    public init(topic: Topic) {
        var items: [Item] = []
        var skipped: [TopicSection] = []
        for (index, section) in topic.activeSections.enumerated() {
            if let take = topic.bestTake(for: section.id) {
                items.append(Item(
                    sectionID: section.id,
                    takeID: take.id,
                    sourceFileName: take.fileName,
                    destinationFileName: FileNaming.exportFileName(position: index + 1, title: section.title)
                ))
            } else {
                skipped.append(section)
            }
        }
        self.items = items
        self.sectionsWithoutBestTake = skipped
    }
}

public enum ExportError: Error, Equatable, LocalizedError {
    case nothingToExport
    case missingFile(String)

    public var errorDescription: String? {
        switch self {
        case .nothingToExport: "No section has a best take yet."
        case let .missingFile(name): "The video “\(name)” is missing, so nothing was exported."
        }
    }
}

public struct Exporter: Sendable {
    public init() {}

    private var files: FileManager { .default }

    /// I5, I6, I8: copies the best takes into a new `final/export-NN/`. Originals are only read.
    public func export(_ stored: StoredTopic, using store: TopicStore) throws -> (stored: StoredTopic, folder: URL) {
        let plan = ExportPlan(topic: stored.topic)
        guard !plan.items.isEmpty else { throw ExportError.nothingToExport }

        for item in plan.items {
            // A take's file name must be a plain name inside `takes/`.
            let isPlainName = item.sourceFileName == (item.sourceFileName as NSString).lastPathComponent
            let path = stored.takesFolder.appending(path: item.sourceFileName).path
            guard isPlainName, files.fileExists(atPath: path) else {
                throw ExportError.missingFile(item.sourceFileName)
            }
        }

        try files.createDirectory(at: stored.finalFolder, withIntermediateDirectories: true)
        let highestOnDisk = ((try? files.contentsOfDirectory(atPath: stored.finalFolder.path)) ?? [])
            .compactMap { $0.hasPrefix("export-") ? Int($0.dropFirst("export-".count)) : nil }
            .max()
        let number = max(stored.topic.nextExportNumber, (highestOnDisk ?? 0) + 1)

        // Copy into a temporary folder, so a half-finished export never looks complete.
        let temporary = stored.finalFolder.appending(
            path: ".export-\(UUID().uuidString).partial", directoryHint: .isDirectory
        )
        try files.createDirectory(at: temporary, withIntermediateDirectories: false)
        let folder = stored.finalFolder.appending(
            path: FileNaming.exportFolderName(number: number), directoryHint: .isDirectory
        )
        do {
            for item in plan.items {
                try files.copyItem(
                    at: stored.takesFolder.appending(path: item.sourceFileName),
                    to: temporary.appending(path: item.destinationFileName)
                )
            }
            try files.moveItem(at: temporary, to: folder)
        } catch {
            // This removes only the copies made just now. Originals are in `takes/`.
            try? files.removeItem(at: temporary)
            throw error
        }

        var updated = stored
        updated.topic.nextExportNumber = number + 1
        try store.save(updated)
        return (updated, folder)
    }
}
