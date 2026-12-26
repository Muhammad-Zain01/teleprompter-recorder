import Foundation
import Testing
@testable import TeleprompterCore

@Suite("Topic storage")
struct TopicStoreTests {
    @Test("Two topics with the same name never share a folder (A6)")
    func sameName() throws {
        let temp = try TemporaryFolder()
        let first = try temp.store.createTopic(named: "RAG Part 1")
        let second = try temp.store.createTopic(named: "rag part 1")

        #expect(first.folder.lastPathComponent == "RAG Part 1")
        #expect(second.folder.lastPathComponent == "rag part 1 2")
        #expect(temp.store.topicFolders().count == 2)
    }

    @Test("Saved topics load back unchanged, with a readable outline (B4)")
    func saveAndLoad() throws {
        let temp = try TemporaryFolder()
        var stored = try temp.store.createTopic(named: "Topic")
        stored.topic.addSection(title: "Hook", body: "- hi")
        try temp.store.save(stored)

        let loaded = try temp.store.load(folder: stored.folder)

        #expect(loaded.topic.sections == stored.topic.sections)
        #expect(loaded.topic.id == stored.topic.id)
        #expect(try temp.read(stored.outlineFile).contains("## Hook"))
        #expect(FileManager.default.fileExists(atPath: stored.backupFile.path))
    }

    @Test("A broken topic file is never overwritten")
    func brokenFile() throws {
        let temp = try TemporaryFolder()
        let stored = try temp.store.createTopic(named: "Topic")
        try temp.write("{ broken", to: stored.dataFile)

        #expect(throws: TopicStoreError.self) { try temp.store.load(folder: stored.folder) }
        #expect(throws: TopicStoreError.self) { try temp.store.save(stored) }
        #expect(try temp.read(stored.dataFile) == "{ broken")
    }

    @Test("A file from a newer app version is left alone")
    func newerVersion() throws {
        let temp = try TemporaryFolder()
        var stored = try temp.store.createTopic(named: "Topic")
        stored.topic.schemaVersion = 99
        try temp.write("{\"schemaVersion\": 99}", to: stored.dataFile)

        #expect(throws: TopicStoreError.newerVersion(folder: "Topic")) {
            try temp.store.load(folder: stored.folder)
        }
    }

    @Test("Take numbers are saved before recording and never reused (H7)")
    func takeNumbers() throws {
        let temp = try TemporaryFolder()
        var stored = try temp.store.createTopic(named: "Topic")
        let hook = stored.topic.addSection(title: "Hook")

        let first = try temp.store.reserveTake(in: stored, sectionID: hook.id)
        #expect(try temp.store.load(folder: stored.folder).topic.section(hook.id)?.nextTakeNumber == 2)

        // Even if the first take is removed, number 1 is not used again.
        var afterDelete = first.stored
        afterDelete.topic.takes.removeAll()
        let second = try temp.store.reserveTake(in: afterDelete, sectionID: hook.id)

        #expect(first.take.fileName == "01-hook_take-01.mov")
        #expect(second.take.fileName == "01-hook_take-02.mov")
    }

    @Test("Existing files on disk are never overwritten")
    func neverOverwrite() throws {
        let temp = try TemporaryFolder()
        var stored = try temp.store.createTopic(named: "Topic")
        let hook = stored.topic.addSection(title: "Hook")
        try temp.write("precious", to: stored.takesFolder.appending(path: "01-hook_take-07.mov"))

        let reserved = try temp.store.reserveTake(in: stored, sectionID: hook.id)

        #expect(reserved.take.number == 8)
        #expect(!FileManager.default.fileExists(atPath: reserved.url.path))
    }

    @Test("Two sections with the same name and position get different files")
    func sameSectionName() throws {
        let temp = try TemporaryFolder()
        var stored = try temp.store.createTopic(named: "Topic")
        let a = stored.topic.addSection(title: "Intro")
        let first = try temp.store.reserveTake(in: stored, sectionID: a.id)

        var next = first.stored
        next.topic.deleteSection(a.id)
        let b = next.topic.addSection(title: "Intro")
        let second = try temp.store.reserveTake(in: next, sectionID: b.id)

        #expect(first.take.fileName != second.take.fileName)
    }

    @Test("Renaming and reordering sections keeps their takes (B1)")
    func renameAndReorder() throws {
        let temp = try TemporaryFolder()
        var stored = try temp.store.createTopic(named: "Topic")
        let hook = stored.topic.addSection(title: "Hook")
        stored.topic.addSection(title: "Problem")
        var result = try pretendRecording(stored, section: hook.id, in: temp, contents: "video")

        result.stored.topic.updateSection(hook.id) { $0.title = "Opening" }
        result.stored.topic.moveSections(fromOffsets: [0], toOffset: 2)

        #expect(result.stored.topic.activeSections.map(\.title) == ["Problem", "Opening"])
        #expect(result.stored.topic.takes(for: hook.id).map(\.fileName) == ["01-hook_take-01.mov"])
    }

    @Test("Move up and move down change one place at a time")
    func moveOneStep() {
        var topic = Topic(name: "T")
        let a = topic.addSection(title: "A")
        topic.addSection(title: "B")
        topic.addSection(title: "C")

        topic.move(sectionID: a.id, by: 1)
        #expect(topic.activeSections.map(\.title) == ["B", "A", "C"])
        topic.move(sectionID: a.id, by: -1)
        topic.move(sectionID: a.id, by: -1)
        #expect(topic.activeSections.map(\.title) == ["A", "B", "C"])
        #expect(topic.section(after: a.id, by: 1)?.title == "B")
        #expect(topic.section(after: a.id, by: -1) == nil)
    }

    @Test("Deleting a section keeps its takes and files, and it can be restored")
    func deleteSection() throws {
        let temp = try TemporaryFolder()
        var stored = try temp.store.createTopic(named: "Topic")
        let hook = stored.topic.addSection(title: "Hook")
        var result = try pretendRecording(stored, section: hook.id, in: temp, contents: "video")

        result.stored.topic.deleteSection(hook.id)
        #expect(result.stored.topic.activeSections.isEmpty)
        #expect(result.stored.topic.takes.count == 1)
        #expect(try temp.read(result.stored.url(for: result.take)) == "video")

        result.stored.topic.restoreSection(hook.id)
        #expect(result.stored.topic.activeSections.map(\.id) == [hook.id])
    }

    @Test("Section state follows the takes (B5)")
    func sectionState() throws {
        let temp = try TemporaryFolder()
        var stored = try temp.store.createTopic(named: "Topic")
        let hook = stored.topic.addSection(title: "Hook")
        #expect(stored.topic.state(of: hook.id) == .notRecorded)

        var result = try pretendRecording(stored, section: hook.id, in: temp, contents: "video")
        #expect(result.stored.topic.state(of: hook.id) == .recorded)

        result.stored.topic.setBestTake(result.take.id, for: hook.id)
        #expect(result.stored.topic.state(of: hook.id) == .bestPicked)
    }

    @Test("Comparing with the disk finds missing, unknown and interrupted takes")
    func reconcile() throws {
        let temp = try TemporaryFolder()
        var stored = try temp.store.createTopic(named: "Topic")
        let hook = stored.topic.addSection(title: "Hook")
        let interrupted = try temp.store.reserveTake(in: stored, sectionID: hook.id)
        try temp.write("?", to: interrupted.stored.takesFolder.appending(path: "mystery.mov"))

        let (updated, report) = temp.store.reconcile(interrupted.stored)

        #expect(report.interruptedTakeIDs == [interrupted.take.id])
        #expect(report.missingTakeIDs == [interrupted.take.id])
        #expect(report.unknownFiles == ["mystery.mov"])
        #expect(updated.topic.takes.first?.isMissing == true)
    }

    @Test("Renaming a topic moves its folder without merging (A1)")
    func renameTopic() throws {
        let temp = try TemporaryFolder()
        _ = try temp.store.createTopic(named: "Taken")
        let stored = try temp.store.createTopic(named: "Draft")

        let renamed = try temp.store.rename(stored, to: "Taken")
        #expect(renamed.folder.lastPathComponent == "Taken 2")
        #expect(try temp.store.load(folder: renamed.folder).topic.name == "Taken")

        let recased = try temp.store.rename(renamed, to: "TAKEN 2")
        #expect(try FileManager.default.contentsOfDirectory(atPath: temp.url.path).sorted() == ["TAKEN 2", "Taken"])
        #expect(try temp.store.load(folder: recased.folder).topic.name == "TAKEN 2")
    }
}

@Suite("Export")
struct ExportTests {
    @Test("Numbers follow the new order, originals stay, old exports stay (I5–I8)")
    func export() throws {
        let temp = try TemporaryFolder()
        var stored = try temp.store.createTopic(named: "Topic")
        let hook = stored.topic.addSection(title: "Hook")
        let problem = stored.topic.addSection(title: "Problem")
        let skipped = stored.topic.addSection(title: "Example")

        var a = try pretendRecording(stored, section: hook.id, in: temp, contents: "hook video")
        a.stored.topic.setBestTake(a.take.id, for: hook.id)
        var b = try pretendRecording(a.stored, section: problem.id, in: temp, contents: "problem video")
        b.stored.topic.setBestTake(b.take.id, for: problem.id)
        b.stored.topic.moveSections(fromOffsets: [1], toOffset: 0)

        #expect(ExportPlan(topic: b.stored.topic).sectionsWithoutBestTake.map(\.id) == [skipped.id])

        let first = try Exporter().export(b.stored, using: temp.store)
        let second = try Exporter().export(first.stored, using: temp.store)

        #expect(first.folder.lastPathComponent == "export-01")
        #expect(second.folder.lastPathComponent == "export-02")
        #expect(try temp.read(first.folder.appending(path: "01-problem.mov")) == "problem video")
        #expect(try temp.read(first.folder.appending(path: "02-hook.mov")) == "hook video")
        #expect(try temp.read(b.stored.url(for: a.take)) == "hook video")
        #expect(try FileManager.default.contentsOfDirectory(atPath: stored.finalFolder.path).sorted()
            == ["export-01", "export-02"])
    }

    @Test("A missing file stops the export before anything is copied")
    func missingFile() throws {
        let temp = try TemporaryFolder()
        var stored = try temp.store.createTopic(named: "Topic")
        let hook = stored.topic.addSection(title: "Hook")
        var result = try pretendRecording(stored, section: hook.id, in: temp, contents: "video")
        result.stored.topic.setBestTake(result.take.id, for: hook.id)
        try FileManager.default.removeItem(at: result.stored.url(for: result.take))

        #expect(throws: ExportError.missingFile(result.take.fileName)) {
            try Exporter().export(result.stored, using: temp.store)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: stored.finalFolder.path).isEmpty)
    }
}
