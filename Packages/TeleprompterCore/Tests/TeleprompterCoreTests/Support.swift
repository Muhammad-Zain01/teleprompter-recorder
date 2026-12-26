import Foundation
@testable import TeleprompterCore

/// A throwaway folder for one test. Tests never touch your real videos.
final class TemporaryFolder {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appending(path: "TeleprompterTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: url) }

    var store: TopicStore { TopicStore(root: url) }

    func write(_ text: String, to file: URL) throws {
        try Data(text.utf8).write(to: file)
    }

    func read(_ file: URL) throws -> String {
        String(decoding: try Data(contentsOf: file), as: UTF8.self)
    }
}

/// Records a pretend take: reserves it, writes a small file and marks it complete.
func pretendRecording(
    _ stored: StoredTopic, section: TopicSection.ID, in folder: TemporaryFolder, contents: String
) throws -> (stored: StoredTopic, take: Take) {
    var result = try folder.store.reserveTake(in: stored, sectionID: section)
    try folder.write(contents, to: result.url)
    result.stored.topic.updateTake(result.take.id) { $0.status = .complete }
    try folder.store.save(result.stored)
    return (result.stored, result.take)
}
