import Foundation
import Testing
@testable import TeleprompterCore

@Suite("File names")
struct FileNamingTests {
    @Test("Take and export names match the spec")
    func specExamples() {
        #expect(FileNaming.takeFileName(position: 1, title: "Hook", takeNumber: 2) == "01-hook_take-02.mov")
        #expect(FileNaming.exportFileName(position: 2, title: "Problem") == "02-problem.mov")
        #expect(FileNaming.exportFolderName(number: 1) == "export-01")
    }

    @Test("Unsafe characters are removed", arguments: [
        ("../../etc/passwd", "etc-passwd"),
        ("What: is / RAG?", "what-is-rag"),
        ("   ", "section"),
        ("اردو سبق", "اردو-سبق"),
        ("हिन्दी पाठ", "हिन्दी-पाठ")
    ])
    func slugs(title: String, expected: String) {
        #expect(FileNaming.slug(for: title) == expected)
    }

    @Test("Folder names cannot escape the save folder or hide")
    func folderNames() {
        #expect(FileNaming.folderName(for: "RAG Part 1") == "RAG Part 1")
        #expect(FileNaming.folderName(for: "../secret") == "secret")
        #expect(FileNaming.folderName(for: "a/b:c\nd") == "a b c d")
        #expect(FileNaming.folderName(for: "...") == "Untitled topic")
    }

    @Test("Very long names stay under the disk limit")
    func longNames() {
        let long = String(repeating: "ہ", count: 500)
        #expect(FileNaming.takeFileName(position: 1, title: long, takeNumber: 1).utf8.count < 255)
        #expect(FileNaming.folderName(for: long).utf8.count < 255)
    }

    @Test("A taken name gets a suffix, ignoring capitals")
    func unusedNames() {
        #expect(FileNaming.unused("RAG", separator: " ", among: ["rag", "RAG 2"]) == "RAG 3")
        #expect(FileNaming.unused("01-a_take-01.mov", separator: "-", among: ["01-A_take-01.MOV"])
            == "01-a_take-01-2.mov")
    }
}

@Suite("Outline (B3, D1)")
struct OutlineTests {
    @Test("Each ## heading becomes a section")
    func headings() {
        let parsed = Outline.parse("## Hook\n- one\n- two\n\n## Problem\r\n### detail\ntext")
        #expect(parsed == [
            .init(title: "Hook", body: "- one\n- two"),
            .init(title: "Problem", body: "### detail\ntext")
        ])
    }

    @Test("Text before the first heading is kept")
    func intro() {
        #expect(Outline.parse("hello\n## Hook").map(\.title) == ["Intro", "Hook"])
        #expect(Outline.parse("\n\n## Hook").map(\.title) == ["Hook"])
        #expect(Outline.parse("just a script").map(\.title) == ["Intro"])
        #expect(Outline.parse("  \n ").isEmpty)
    }

    @Test("Headings inside a code block do not split sections")
    func codeBlocks() {
        #expect(Outline.parse("## Demo\n```\n## not a heading\n```").count == 1)
    }

    @Test("Bullets drop list marks and empty lines")
    func bullets() {
        #expect(Outline.bullets(in: "- one\n\n* two\n• three\n-\nplain line") == ["one", "two", "three", "plain line"])
    }

    @Test("outline.md can be read back into the same sections")
    func roundTrip() {
        var topic = Topic(name: "RAG Part 1")
        topic.addSection(title: "Hook", body: "- one")
        let removed = topic.addSection(title: "Old", body: "gone")
        topic.deleteSection(removed.id)

        let markdown = Outline.markdown(for: topic)

        #expect(markdown == "# RAG Part 1\n\n## Hook\n\n- one\n")
    }
}
