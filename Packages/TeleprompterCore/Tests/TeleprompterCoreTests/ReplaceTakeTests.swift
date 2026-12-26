import Foundation
import Testing
@testable import TeleprompterCore

@Suite("Replacing a take with its edited video")
struct ReplaceTakeTests {
    private struct Refused: Error {}

    private func setUp() throws -> (TemporaryFolder, StoredTopic, Take, edited: URL, trash: URL) {
        let temp = try TemporaryFolder()
        var stored = try temp.store.createTopic(named: "Topic")
        let hook = stored.topic.addSection(title: "Hook")
        try temp.store.save(stored)
        var made = try pretendRecording(stored, section: hook.id, in: temp, contents: "original")
        made.stored.topic.setBestTake(made.take.id, for: hook.id)
        try temp.store.save(made.stored)
        let edited = made.stored.takesFolder.appending(path: ".edit-1.mov")
        try temp.write("edited", to: edited)
        let trash = temp.url.appending(path: "old.mov")
        return (temp, made.stored, made.take, edited, trash)
    }

    @Test("The take keeps its name and best mark, and the old video is kept in the Trash")
    func replace() throws {
        let (temp, stored, take, edited, trash) = try setUp()
        let result = try temp.store.replaceTakeFile(
            in: stored, takeID: take.id, with: edited, details: .init(durationSeconds: 2),
            trash: { try FileManager.default.moveItem(at: $0, to: trash) }
        )
        let updated = try #require(result.topic.takes.first)

        #expect(updated.fileName == take.fileName && updated.number == take.number)
        #expect(updated.details.durationSeconds == 2)
        #expect(result.topic.bestTake(for: take.sectionID)?.id == take.id)
        #expect(try temp.read(result.url(for: updated)) == "edited")
        #expect(try temp.read(trash) == "original")
        #expect(!FileManager.default.fileExists(atPath: edited.path))
    }

    @Test("If the Trash refuses, nothing changes")
    func trashFails() throws {
        let (temp, stored, take, edited, _) = try setUp()
        #expect(throws: Refused.self) {
            try temp.store.replaceTakeFile(
                in: stored, takeID: take.id, with: edited, details: .init(), trash: { _ in throw Refused() }
            )
        }
        #expect(try temp.read(stored.url(for: take)) == "original")
    }

    @Test("Without an edited video, the original is never trashed")
    func noEditedFile() throws {
        let (temp, stored, take, edited, _) = try setUp()
        try FileManager.default.removeItem(at: edited)
        var asked = false
        #expect(throws: (any Error).self) {
            try temp.store.replaceTakeFile(
                in: stored, takeID: take.id, with: edited, details: .init(), trash: { _ in asked = true }
            )
        }
        #expect(!asked)
        #expect(try temp.read(stored.url(for: take)) == "original")
    }
}

@Suite("Retaking a take (H7)")
struct RetakeTests {
    private struct Refused: Error {}

    /// Take 1 is the best take. Take 2 is the new recording that should replace it.
    private func setUp() throws -> (TemporaryFolder, StoredTopic, old: Take, new: Take, trash: URL) {
        let temp = try TemporaryFolder()
        var stored = try temp.store.createTopic(named: "Topic")
        let hook = stored.topic.addSection(title: "Hook")
        try temp.store.save(stored)
        var first = try pretendRecording(stored, section: hook.id, in: temp, contents: "old")
        first.stored.topic.setBestTake(first.take.id, for: hook.id)
        try temp.store.save(first.stored)
        var second = try pretendRecording(first.stored, section: hook.id, in: temp, contents: "new")
        second.stored.topic.updateTake(second.take.id) { $0.details.durationSeconds = 9 }
        return (temp, second.stored, first.take, second.take, temp.url.appending(path: "trashed.mov"))
    }

    @Test("The new video takes the old take's place, and the old video is kept in the Trash")
    func retake() throws {
        let (temp, stored, old, new, trash) = try setUp()
        let result = try temp.store.finishRetake(
            in: stored, newTakeID: new.id, replacing: old.id,
            trash: { try FileManager.default.moveItem(at: $0, to: trash) }
        )
        let only = try #require(result.topic.takes.first)

        #expect(result.topic.takes.count == 1)
        #expect(only.id == old.id && only.number == 1 && only.fileName == old.fileName)
        #expect(only.details.durationSeconds == 9)
        #expect(result.topic.bestTake(for: old.sectionID)?.id == old.id)
        #expect(try temp.read(result.url(for: only)) == "new")
        #expect(try temp.read(trash) == "old")
        #expect(!FileManager.default.fileExists(atPath: stored.url(for: new).path))
        #expect(try temp.store.load(folder: result.folder).topic.takes.map(\.id) == [old.id])

        // The next new take is take 2, not take 3.
        #expect(try temp.store.reserveTake(in: result, sectionID: old.sectionID).take.number == 2)
    }

    @Test("If the Trash refuses, both takes stay as they are")
    func trashFails() throws {
        let (temp, stored, old, new, _) = try setUp()
        #expect(throws: Refused.self) {
            try temp.store.finishRetake(
                in: stored, newTakeID: new.id, replacing: old.id, trash: { _ in throw Refused() }
            )
        }
        #expect(try temp.read(stored.url(for: old)) == "old")
        #expect(try temp.read(stored.url(for: new)) == "new")
    }

    @Test("Without a new video, the old one is never trashed")
    func noNewFile() throws {
        let (temp, stored, old, new, _) = try setUp()
        try FileManager.default.removeItem(at: stored.url(for: new))
        var asked = false
        #expect(throws: (any Error).self) {
            try temp.store.finishRetake(
                in: stored, newTakeID: new.id, replacing: old.id, trash: { _ in asked = true }
            )
        }
        #expect(!asked)
        #expect(try temp.read(stored.url(for: old)) == "old")
    }

    @Test("It works when you already deleted the old file yourself")
    func oldFileMissing() throws {
        let (temp, stored, old, new, _) = try setUp()
        try FileManager.default.removeItem(at: stored.url(for: old))
        let result = try temp.store.finishRetake(
            in: stored, newTakeID: new.id, replacing: old.id, trash: { _ in Issue.record("Nothing to trash") }
        )
        #expect(result.topic.takes.map(\.isUsable) == [true])
        #expect(try temp.read(stored.url(for: old)) == "new")
    }

    @Test("A temporary number is only given back if nothing newer was numbered")
    func returnedNumbers() throws {
        var topic = Topic(name: "Topic")
        let hook = topic.addSection(title: "Hook")
        let take = Take(
            sectionID: hook.id, number: 2, fileName: "a.mov", titleAtRecording: "Hook", positionAtRecording: 1
        )
        topic.updateSection(hook.id) { $0.nextTakeNumber = 4 }
        topic.returnTakeNumber(of: take)
        #expect(topic.section(hook.id)?.nextTakeNumber == 4)
        topic.updateSection(hook.id) { $0.nextTakeNumber = 3 }
        topic.returnTakeNumber(of: take)
        #expect(topic.section(hook.id)?.nextTakeNumber == 2)
    }
}
