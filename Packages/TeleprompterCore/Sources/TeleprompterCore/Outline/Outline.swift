import Foundation

/// Turning text into sections and bullets, and back into Markdown.
public enum Outline {
    public struct ParsedSection: Equatable, Sendable {
        public let title: String
        public let body: String

        public init(title: String, body: String) {
            self.title = title
            self.body = body
        }
    }

    /// B3: each "## Heading" becomes a section. Text before the first heading becomes "Intro",
    /// so pasted text is never thrown away.
    public static func parse(_ text: String) -> [ParsedSection] {
        var sections: [ParsedSection] = []
        var title: String?
        var lines: [Substring] = []
        var insideCodeBlock = false

        func finishSection() {
            let body = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if let title {
                sections.append(ParsedSection(title: title, body: body))
            } else if !body.isEmpty {
                sections.append(ParsedSection(title: "Intro", body: body))
            }
            lines = []
        }

        for line in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") { insideCodeBlock.toggle() }

            if !insideCodeBlock, line.hasPrefix("## ") {
                finishSection()
                let heading = line.dropFirst(3).trimmingCharacters(in: .whitespaces)
                title = heading.isEmpty ? "Untitled section" : heading
            } else {
                lines.append(line)
            }
        }
        finishSection()
        return sections
    }

    /// D1: what the teleprompter moves between. Each non-empty line, without its list mark.
    public static func bullets(in body: String) -> [String] {
        body.split(whereSeparator: \.isNewline).compactMap { line in
            var text = line.trimmingCharacters(in: .whitespaces)
            for mark in ["- ", "* ", "• "] where text.hasPrefix(mark) {
                text = String(text.dropFirst(mark.count)).trimmingCharacters(in: .whitespaces)
                break
            }
            return text.isEmpty || ["-", "*", "•"].contains(text) ? nil : text
        }
    }

    /// The readable copy saved as `outline.md`.
    public static func markdown(for topic: Topic) -> String {
        var blocks = ["# \(topic.name)"]
        for section in topic.activeSections {
            blocks.append("## \(section.title)")
            let body = section.body.trimmingCharacters(in: .newlines)
            if !body.isEmpty { blocks.append(body) }
        }
        return blocks.joined(separator: "\n\n") + "\n"
    }
}
