import SwiftUI
import TeleprompterCore

/// B5: not recorded, recorded, or best take picked.
struct SectionStateIcon: View {
    let state: SectionState

    var body: some View {
        Image(systemName: icon)
            .font(Theme.TextStyle.body)
            .foregroundStyle(color)
            .help(label)
            .accessibilityLabel(label)
    }

    private var icon: String {
        switch state {
        case .notRecorded: "circle"
        case .recorded: "video.circle.fill"
        case .bestPicked: "star.circle.fill"
        }
    }

    private var color: Color {
        switch state {
        case .notRecorded: Theme.Palette.textTertiary
        case .recorded: Theme.Palette.accentInk
        case .bestPicked: Theme.Palette.success
        }
    }

    private var label: String {
        switch state {
        case .notRecorded: "Not recorded"
        case .recorded: "Recorded, no best take yet"
        case .bestPicked: "Best take picked"
        }
    }
}

/// Reorder or delete a section, from its row or from the editor.
struct SectionMenuItems: View {
    let app: AppState
    let id: TopicSection.ID

    private var library: TopicLibrary { app.library }

    var body: some View {
        let position = library.topic?.position(of: id) ?? 0
        Button("Move up", systemImage: "arrow.up") { library.edit { $0.move(sectionID: id, by: -1) } }
            .disabled(position <= 1)
        Button("Move down", systemImage: "arrow.down") { library.edit { $0.move(sectionID: id, by: 1) } }
            .disabled(position >= (library.topic?.activeSections.count ?? 0))
        Divider()
        // Its recordings are kept, and you can restore it.
        Button("Delete section", systemImage: "trash", role: .destructive) { library.deleteSection(id) }
            .disabled(app.recorder.activeSectionID == id)
    }
}

/// The sections of the open topic: choose, drag to reorder, delete and restore (B1, B5).
struct SectionListView: View {
    let app: AppState

    @State private var showsDeleted = false

    private var library: TopicLibrary { app.library }

    var body: some View {
        VStack(spacing: Theme.Spacing.s) {
            List {
                ForEach(library.topic?.activeSections ?? []) { section in
                    row(section)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
                .onMove { source, offset in
                    library.edit { $0.moveSections(fromOffsets: source, toOffset: offset) }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)

            if let deleted = library.topic?.deletedSections, !deleted.isEmpty {
                deletedList(deleted)
            }

            Button {
                library.addSection()
            } label: {
                Label("Add section", systemImage: "plus").frame(maxWidth: .infinity)
            }
            .buttonStyle(.theme(.secondary))
        }
        .padding(Theme.Spacing.s)
        .background(Theme.Palette.surface, in: RoundedRectangle(cornerRadius: Theme.Corner.large))
    }

    private func row(_ section: TopicSection) -> some View {
        let position = library.topic?.position(of: section.id) ?? 0
        let isSelected = library.selectedSectionID == section.id
        return HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.s) {
            Text("\(position)")
                .font(Theme.TextStyle.bodyStrong.monospacedDigit())
                .foregroundStyle(isSelected ? Theme.Palette.accentInk : Theme.Palette.textSecondary)
            Text(section.title.isEmpty ? "Untitled section" : section.title)
                .font(Theme.TextStyle.bodyStrong)
                .lineLimit(2)
            Spacer(minLength: 0)
            SectionStateIcon(state: library.topic?.state(of: section.id) ?? .notRecorded)
        }
        .padding(Theme.Spacing.s)
        .background(
            isSelected ? Theme.Palette.accentSoft : .clear,
            in: RoundedRectangle(cornerRadius: Theme.Corner.medium)
        )
        .contentShape(Rectangle())
        .onTapGesture { library.select(section.id) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { library.select(section.id) }
        .contextMenu { SectionMenuItems(app: app, id: section.id) }
    }

    private func deletedList(_ sections: [TopicSection]) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Button {
                showsDeleted.toggle()
            } label: {
                Label("Deleted sections (\(sections.count))",
                      systemImage: showsDeleted ? "chevron.down" : "chevron.right")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.theme(.ghost))

            if showsDeleted {
                ScrollView {
                    ForEach(sections) { section in
                        let count = library.topic?.takes(for: section.id).count ?? 0
                        HStack {
                            VStack(alignment: .leading) {
                                Text(section.title).font(Theme.TextStyle.body).lineLimit(1)
                                Text(count == 1 ? "1 take kept" : "\(count) takes kept")
                                    .font(Theme.TextStyle.caption)
                                    .foregroundStyle(Theme.Palette.textSecondary)
                            }
                            Spacer(minLength: 0)
                            IconButton(systemName: "arrow.uturn.backward", label: "Restore \(section.title)") {
                                library.restoreSection(section.id)
                            }
                        }
                        .padding(.horizontal, Theme.Spacing.s)
                    }
                }
                .frame(maxHeight: Theme.Layout.deletedListHeight)
            }
        }
    }
}
