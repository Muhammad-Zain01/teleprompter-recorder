import Foundation

/// One video topic. It is saved as `topic.json` inside its own folder.
public struct Topic: Codable, Identifiable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public let id: UUID
    public var name: String
    public let createdAt: Date
    public var updatedAt: Date
    public var nextExportNumber: Int
    /// In editor order. Deleted sections stay here, hidden, so their takes are never lost.
    public var sections: [TopicSection]
    public var takes: [Take]

    public init(
        id: UUID = UUID(),
        name: String,
        createdAt: Date = .now,
        sections: [TopicSection] = [],
        takes: [Take] = []
    ) {
        self.schemaVersion = Self.currentSchemaVersion
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.updatedAt = createdAt
        self.nextExportNumber = 1
        self.sections = sections
        self.takes = takes
    }

    // MARK: - Reading

    public var activeSections: [TopicSection] { sections.filter { !$0.isDeleted } }
    public var deletedSections: [TopicSection] { sections.filter(\.isDeleted) }

    public func section(_ id: TopicSection.ID) -> TopicSection? {
        sections.first { $0.id == id }
    }

    /// 1-based position among the sections you can see. This is the number used in file names.
    public func position(of id: TopicSection.ID) -> Int? {
        activeSections.firstIndex { $0.id == id }.map { $0 + 1 }
    }

    public func takes(for sectionID: TopicSection.ID) -> [Take] {
        takes.filter { $0.sectionID == sectionID }.sorted { $0.number < $1.number }
    }

    /// The best take, only if its video can actually be used.
    public func bestTake(for sectionID: TopicSection.ID) -> Take? {
        guard let bestID = section(sectionID)?.bestTakeID else { return nil }
        return takes.first { $0.id == bestID && $0.sectionID == sectionID && $0.isUsable }
    }

    /// B5: not recorded, recorded, or best take picked.
    public func state(of sectionID: TopicSection.ID) -> SectionState {
        if bestTake(for: sectionID) != nil { return .bestPicked }
        return takes(for: sectionID).contains(where: \.isUsable) ? .recorded : .notRecorded
    }

    // MARK: - Changing sections (B1)

    @discardableResult
    public mutating func addSection(title: String, body: String = "") -> TopicSection {
        let section = TopicSection(title: title, body: body)
        sections.append(section)
        return section
    }

    public mutating func updateSection(_ id: TopicSection.ID, _ change: (inout TopicSection) -> Void) {
        guard let index = sections.firstIndex(where: { $0.id == id }) else { return }
        change(&sections[index])
    }

    /// Hides the section. Its takes and video files are not touched.
    public mutating func deleteSection(_ id: TopicSection.ID) {
        updateSection(id) { $0.isDeleted = true }
    }

    /// Brings a deleted section back at the end of the list.
    public mutating func restoreSection(_ id: TopicSection.ID) {
        guard let index = sections.firstIndex(where: { $0.id == id && $0.isDeleted }) else { return }
        var section = sections.remove(at: index)
        section.isDeleted = false
        sections.append(section)
    }

    /// Reorders the visible sections. `offset` is the "insert before" position, as SwiftUI's `onMove` reports it.
    public mutating func moveSections(fromOffsets source: IndexSet, toOffset offset: Int) {
        var visible = activeSections
        let valid = source.filter { visible.indices.contains($0) }
        let moving = valid.map { visible[$0] }
        let insertAt = offset - valid.filter { $0 < offset }.count
        for index in valid.reversed() { visible.remove(at: index) }
        visible.insert(contentsOf: moving, at: min(max(insertAt, 0), visible.count))
        sections = visible + deletedSections
    }

    /// Moves one visible section up (-1) or down (+1).
    public mutating func move(sectionID: TopicSection.ID, by step: Int) {
        guard let index = activeSections.firstIndex(where: { $0.id == sectionID }),
              activeSections.indices.contains(index + step), step != 0
        else { return }
        moveSections(fromOffsets: [index], toOffset: step > 0 ? index + step + 1 : index + step)
    }

    /// I3: marks a take as best. Passing `nil` clears the choice.
    public mutating func setBestTake(_ takeID: Take.ID?, for sectionID: TopicSection.ID) {
        if let takeID, !takes.contains(where: { $0.id == takeID && $0.sectionID == sectionID }) {
            return
        }
        updateSection(sectionID) { $0.bestTakeID = takeID }
    }

    public mutating func updateTake(_ id: Take.ID, _ change: (inout Take) -> Void) {
        guard let index = takes.firstIndex(where: { $0.id == id }) else { return }
        change(&takes[index])
    }

    /// Takes a take off the list. Its number stays used, because the section's counter only goes up.
    /// This does not touch the video file.
    public mutating func removeTake(_ id: Take.ID) {
        takes.removeAll { $0.id == id }
        for index in sections.indices where sections[index].bestTakeID == id {
            sections[index].bestTakeID = nil
        }
    }

    /// Gives back the number of a try that did not become a take of its own, if nothing newer
    /// was numbered since. Only for retakes: a normal take's number stays used.
    public mutating func returnTakeNumber(of take: Take) {
        updateSection(take.sectionID) {
            if $0.nextTakeNumber == take.number + 1 { $0.nextTakeNumber = take.number }
        }
    }

    /// The visible section before or after this one, if there is one (J6, H8).
    public func section(after id: TopicSection.ID, by step: Int) -> TopicSection? {
        guard let index = activeSections.firstIndex(where: { $0.id == id }),
              activeSections.indices.contains(index + step)
        else { return nil }
        return activeSections[index + step]
    }
}

/// One part of a video, such as "Hook". (Named this way because SwiftUI already has `Section`.)
public struct TopicSection: Codable, Identifiable, Equatable, Sendable {
    /// Hidden ID. Takes link to this, so renaming or reordering never loses them.
    public let id: UUID
    public var title: String
    /// Bullet points or a full script.
    public var body: String
    public var bestTakeID: UUID?
    /// Two takes never share a number. Only a retake gives its temporary number back.
    public var nextTakeNumber: Int
    public var isDeleted: Bool

    public init(id: UUID = UUID(), title: String, body: String = "") {
        self.id = id
        self.title = title
        self.body = body
        self.bestTakeID = nil
        self.nextTakeNumber = 1
        self.isDeleted = false
    }
}

public enum SectionState: Equatable, Sendable {
    case notRecorded
    case recorded
    case bestPicked
}
