import Foundation

/// Every rule for naming folders and files lives here.
public enum FileNaming {
    private static let maxCharacters = 60
    /// Mac file names are limited to 255 bytes. Some letters take several bytes.
    private static let maxBytes = 180

    /// A topic folder name. Keeps spaces, capitals and non-English letters.
    public static func folderName(for topicName: String) -> String {
        cleaned(topicName, fallback: "Untitled topic")
    }

    /// Keeps the name readable, but removes what a file name can't hold.
    private static func cleaned(_ text: String, fallback: String) -> String {
        let cleaned = String(String.UnicodeScalarView(text.unicodeScalars.map { scalar in
            scalar == "/" || scalar == ":" || CharacterSet.controlCharacters.contains(scalar) ? " " : scalar
        }))
        var name = cleaned.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        while name.hasPrefix(".") { name.removeFirst() }
        name = shortened(name.trimmingCharacters(in: .whitespaces))
        return name.isEmpty ? fallback : name
    }

    /// The short form of a section title used in file names: "The Problem!" becomes "the-problem".
    public static func slug(for title: String) -> String {
        // `alphanumerics` includes combining marks, which Urdu, Hindi and others need.
        let pieces = title.lowercased().precomposedStringWithCanonicalMapping.unicodeScalars
            .split { !CharacterSet.alphanumerics.contains($0) }
            .map { String(String.UnicodeScalarView($0)) }
        let slug = shortened(pieces.joined(separator: "-"))
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return slug.isEmpty ? "section" : slug
    }

    /// `01-hook_take-01.mov`
    public static func takeFileName(position: Int, title: String, takeNumber: Int) -> String {
        "\(twoDigits(position))-\(slug(for: title))_take-\(twoDigits(takeNumber)).mov"
    }

    /// The file name for a take you renamed: "Best one, calm!" becomes `Best one, calm!.mov`.
    public static func customTakeFileName(for name: String) -> String {
        "\(cleaned(name, fallback: "Take")).mov"
    }

    /// `01-hook.mov`
    public static func exportFileName(position: Int, title: String) -> String {
        "\(twoDigits(position))-\(slug(for: title)).mov"
    }

    /// `export-01`
    public static func exportFolderName(number: Int) -> String {
        "export-\(twoDigits(number))"
    }

    /// A key for comparing names the way a Mac disk does: ignoring capitals.
    public static func comparisonKey(_ name: String) -> String {
        name.precomposedStringWithCanonicalMapping.lowercased()
    }

    /// `base` if free, otherwise `base<separator>2`, `base<separator>3` and so on.
    /// For files, the number goes before the extension.
    public static func unused(_ base: String, separator: String, among existing: some Sequence<String>) -> String {
        let taken = Set(existing.map(comparisonKey))
        guard taken.contains(comparisonKey(base)) else { return base }

        let ext = base.hasSuffix(".mov") ? ".mov" : ""
        let stem = String(base.dropLast(ext.count))
        var number = 2
        while taken.contains(comparisonKey("\(stem)\(separator)\(number)\(ext)")) { number += 1 }
        return "\(stem)\(separator)\(number)\(ext)"
    }

    /// The take number inside a file name, if that file belongs to a section with this title.
    public static func takeNumber(inFileName fileName: String, title: String) -> Int? {
        let pattern = "^\\d+-\(NSRegularExpression.escapedPattern(for: slug(for: title)))_take-(\\d+)(-\\d+)?\\.mov$"
        let name = comparisonKey(fileName)
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)),
              let range = Range(match.range(at: 1), in: name)
        else { return nil }
        return Int(name[range])
    }

    private static func twoDigits(_ number: Int) -> String {
        number < 10 ? "0\(number)" : "\(number)"
    }

    private static func shortened(_ text: String) -> String {
        var result = String(text.prefix(maxCharacters))
        while result.utf8.count > maxBytes { result.removeLast() }
        return result.trimmingCharacters(in: .whitespaces)
    }
}
