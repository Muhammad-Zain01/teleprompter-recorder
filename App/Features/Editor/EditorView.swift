import SwiftUI
import TeleprompterCore

/// Sections on the left, bullet points in the middle, takes on the right.
struct EditorView: View {
    let app: AppState

    @State private var isRenaming = false
    @State private var isPasting = false
    @State private var exported: (folder: URL, count: Int)?

    private var library: TopicLibrary { app.library }

    var body: some View {
        if let stored = library.current {
            VStack(spacing: Theme.Spacing.m) {
                header(stored)
                banners
                HStack(spacing: Theme.Spacing.m) {
                    SectionListView(app: app)
                        .frame(width: Theme.Layout.sectionsWidth)
                    textColumn
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    takesColumn
                        .frame(width: Theme.Layout.takesWidth)
                }
            }
            .padding(Theme.Spacing.l)
            .sheet(isPresented: $isRenaming) {
                NameSheet(title: "Rename topic", actionTitle: "Rename", initialName: stored.topic.name) {
                    library.rename(to: $0)
                }
            }
            .sheet(isPresented: $isPasting) {
                PasteOutlineSheet { library.addSections(from: $0) }
            }
            .onChange(of: stored.topic.id) { exported = nil }
        } else {
            EmptyState(
                systemImage: "list.bullet.rectangle",
                title: "No topic is open",
                message: "Open a topic to write its sections and bullet points."
            ) {
                Button("Go to topics") { app.screen = .home }
                    .buttonStyle(.theme(.primary))
            }
        }
    }

    private func header(_ stored: StoredTopic) -> some View {
        HStack(spacing: Theme.Spacing.s) {
            Text(stored.topic.name)
                .font(Theme.TextStyle.title)
                .lineLimit(1)
                .truncationMode(.middle)
            IconMenu(label: "Topic actions") {
                Button("Rename…", systemImage: "pencil") { isRenaming = true }
                    .disabled(app.recorder.isBusy)
                Button("Show in Finder", systemImage: "folder") { app.system.revealInFinder(stored.folder) }
                Divider()
                Button("Close topic", systemImage: "xmark") {
                    library.close()
                    app.screen = .home
                }
                .disabled(app.recorder.isBusy)
            }
            Text(library.hasUnsavedChanges ? "Saving…" : "Saved")
                .font(Theme.TextStyle.caption)
                .foregroundStyle(Theme.Palette.textTertiary)
            Spacer()
            Button("Paste outline", systemImage: "doc.on.clipboard") { isPasting = true }
                .buttonStyle(.theme(.secondary))
            ExportButton(app: app) { exported = ($0, $1) }
        }
    }

    @ViewBuilder private var banners: some View {
        if let notice = library.notice {
            Banner(text: notice) { library.notice = nil }
        }
        if let exported {
            HStack {
                Banner(
                    kind: .success,
                    text: "Exported \(exported.count == 1 ? "1 video" : "\(exported.count) videos") to "
                        + "final/\(exported.folder.lastPathComponent)."
                ) { self.exported = nil }
                Button("Show in Finder") { app.system.revealInFinder(exported.folder) }
                    .buttonStyle(.theme(.secondary))
            }
        }
    }

    @ViewBuilder private var textColumn: some View {
        if let section = library.selectedSection {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                HStack(spacing: Theme.Spacing.xs) {
                    ThemeTextField(placeholder: "Section title", text: Binding(
                        get: { library.topic?.section(section.id)?.title ?? "" },
                        set: { title in
                            library.edit { $0.updateSection(section.id) { $0.title = title } }
                        }
                    ))
                    IconMenu(label: "Section actions") {
                        SectionMenuItems(app: app, id: section.id)
                    }
                }
                ThemeTextEditor(
                    text: Binding(
                        get: { library.topic?.section(section.id)?.body ?? "" },
                        set: { body in
                            library.edit { $0.updateSection(section.id) { $0.body = body } }
                        }
                    ),
                    placeholder: "Write bullet points or your full script. Each line is one bullet.",
                    label: "Bullet points"
                )
                // A fresh editor for each section keeps its undo history separate.
                .id(section.id)
            }
        } else {
            EmptyState(
                systemImage: "text.badge.plus",
                title: "No sections yet",
                message: "Add a section, or paste a whole outline."
            ) {
                HStack {
                    Button("Add section") { library.addSection() }
                        .buttonStyle(.theme(.primary))
                    Button("Paste outline") { isPasting = true }
                        .buttonStyle(.theme(.secondary))
                }
            }
        }
    }

    private var takesColumn: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            Text("Takes")
                .font(Theme.TextStyle.heading)
                .frame(minHeight: Theme.Control.height)
            if let section = library.selectedSection {
                ScrollView { TakesListView(app: app, sectionID: section.id) }
                Button {
                    app.screen = .record
                } label: {
                    Label("Record this section", systemImage: "record.circle").frame(maxWidth: .infinity)
                }
                .buttonStyle(.theme(.secondary))
            } else {
                Spacer()
            }
            if !library.unknownFiles.isEmpty {
                Text("The takes folder has \(library.unknownFiles.count) video(s) that no section lists. "
                    + "They were left untouched.")
                    .font(Theme.TextStyle.caption)
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}
