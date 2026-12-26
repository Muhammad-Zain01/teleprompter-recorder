import Foundation
import Testing
@testable import TeleprompterCore

@Suite("Renaming and trimming takes")
struct RenameAndTrimTests {
    private func topicWithTwoTakes() throws -> (TemporaryFolder, StoredTopic, Take, Take) {
        let temp = try TemporaryFolder()
        var stored = try temp.store.createTopic(named: "Topic")
        let hook = stored.topic.addSection(title: "Hook")
        try temp.store.save(stored)
        let first = try pretendRecording(stored, section: hook.id, in: temp, contents: "one")
        let second = try pretendRecording(first.stored, section: hook.id, in: temp, contents: "two")
        return (temp, second.stored, first.take, second.take)
    }

    @Test("Renaming a take renames its file and saves the name")
    func rename() throws {
        let (temp, stored, take, _) = try topicWithTwoTakes()
        let renamed = try temp.store.renameTake(in: stored, takeID: take.id, to: "  Calm intro  ")
        let updated = try #require(renamed.topic.takes.first { $0.id == take.id })

        #expect(updated.name == "Calm intro")
        #expect(updated.displayName == "Calm intro")
        #expect(updated.fileName == "Calm intro.mov")
        #expect(try temp.read(renamed.url(for: updated)) == "one")
        #expect(!FileManager.default.fileExists(atPath: stored.url(for: take).path))
        let loaded = try temp.store.load(folder: stored.folder).topic.takes
        #expect(loaded.map(\.fileName) == renamed.topic.takes.map(\.fileName))
        #expect(loaded.map(\.name) == renamed.topic.takes.map(\.name))
    }

    @Test("Two takes with the same name never overwrite each other")
    func sameName() throws {
        let (temp, stored, first, second) = try topicWithTwoTakes()
        let once = try temp.store.renameTake(in: stored, takeID: first.id, to: "Intro")
        let twice = try temp.store.renameTake(in: once, takeID: second.id, to: "intro")
        let names = twice.topic.takes.map(\.fileName)

        #expect(names == ["Intro.mov", "intro-2.mov"])
        #expect(try temp.read(twice.takesFolder.appending(path: "Intro.mov")) == "one")
        #expect(try temp.read(twice.takesFolder.appending(path: "intro-2.mov")) == "two")
    }

    @Test("Changing only capitals works, and an empty name keeps the file")
    func capitalsAndEmpty() throws {
        let (temp, stored, take, _) = try topicWithTwoTakes()
        let once = try temp.store.renameTake(in: stored, takeID: take.id, to: "intro")
        let twice = try temp.store.renameTake(in: once, takeID: take.id, to: "Intro")
        #expect(twice.topic.takes.first?.fileName == "Intro.mov")

        let cleared = try temp.store.renameTake(in: twice, takeID: take.id, to: " ")
        let updated = try #require(cleared.topic.takes.first)
        #expect(updated.name == nil)
        #expect(updated.displayName == "Take 1")
        #expect(updated.fileName == "Intro.mov")
        #expect(try temp.read(cleared.url(for: updated)) == "one")
    }

    @Test("Unsafe characters are removed from the file name")
    func unsafeName() {
        #expect(FileNaming.customTakeFileName(for: "a/b: c") == "a b c.mov")
        #expect(FileNaming.customTakeFileName(for: "...") == "Take.mov")
    }

    @Test("A take that is still recording can't be renamed")
    func recording() throws {
        let temp = try TemporaryFolder()
        var stored = try temp.store.createTopic(named: "Topic")
        let hook = stored.topic.addSection(title: "Hook")
        try temp.store.save(stored)
        let reserved = try temp.store.reserveTake(in: stored, sectionID: hook.id)

        #expect(throws: TopicStoreError.recordingInProgress) {
            try temp.store.renameTake(in: reserved.stored, takeID: reserved.take.id, to: "New")
        }
    }

    @Test("Renamed files don't bring take numbers back")
    func numbersAfterRename() throws {
        let (temp, stored, _, second) = try topicWithTwoTakes()
        let renamed = try temp.store.renameTake(in: stored, takeID: second.id, to: "Keeper")
        let next = try temp.store.reserveTake(in: renamed, sectionID: second.sectionID)
        #expect(next.take.number == 3)
    }

    @Test("The trim range stays inside the take and keeps a minimum length")
    func trimRange() {
        var range = TrimRange(duration: 10)
        #expect(range.isWholeTake)

        range.setStart(2)
        range.setEnd(8.5)
        #expect(range.start == 2 && range.end == 8.5 && range.length == 6.5)
        #expect(!range.isWholeTake)

        range.setStart(9)
        #expect(range.start == 8)
        range.setEnd(-3)
        #expect(range.end == 8.5)
        range.setStart(-1)
        range.setEnd(40)
        #expect(range.start == 0 && range.end == 10)

        var short = TrimRange(duration: 0.3)
        short.setStart(0.2)
        #expect(short.start == 0)
    }

    @Test("Trim times read like a clock")
    func labels() {
        #expect(TrimRange.label(0) == "0:00.0")
        #expect(TrimRange.label(65.34) == "1:05.3")
        #expect(TrimRange.label(9.96) == "0:10.0")
    }
}
