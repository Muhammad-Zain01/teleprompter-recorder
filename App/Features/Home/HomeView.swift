import SwiftUI
import TeleprompterCore

/// Your topics and where they are saved (A1, A3, A4, A5).
struct HomeView: View {
    let app: AppState

    @State private var isNaming = false

    private var library: TopicLibrary { app.library }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            HStack {
                Text("Topics").font(Theme.TextStyle.title)
                Spacer()
                Button("New topic", systemImage: "plus") { isNaming = true }
                    .buttonStyle(.theme(.primary))
                    .keyboardShortcut("n", modifiers: .command)
                    .disabled(app.recorder.isBusy)
            }

            if library.summaries.isEmpty {
                EmptyState(
                    systemImage: "folder.badge.plus", title: "No topics yet",
                    message: "A topic holds the script, takes and exports of one video, in its own folder."
                )
            } else {
                ScrollView {
                    CardGrid(minimumWidth: Theme.Layout.topicCardWidth, spacing: Theme.Spacing.m) {
                        ForEach(library.summaries) { TopicCard(app: app, summary: $0) }
                    }
                    // Room for the cards' shadows.
                    .padding(Theme.Spacing.xxs)
                }
                .scrollIndicators(.automatic)
            }

            SaveFolderBar(app: app)
        }
        .padding(Theme.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { library.refresh() }
        .sheet(isPresented: $isNaming) {
            NewTopicSheet(app: app)
        }
    }
}

/// A3: where new topic folders go. Change it here or in Settings.
struct SaveFolderBar: View {
    let app: AppState

    private var folder: URL { app.settings.value.saveFolder }

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Image(systemName: "folder")
                .foregroundStyle(Theme.Palette.textSecondary)
            Text("New topics are saved in \((folder.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath)")
                .foregroundStyle(Theme.Palette.textSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
            Spacer(minLength: Theme.Spacing.s)
            Button("Change…") {
                if let chosen = app.system.chooseFolder(startingAt: folder) {
                    app.library.changeSaveFolder(to: chosen)
                }
            }
            .buttonStyle(.theme(.secondary))
            IconMenu(label: "More") {
                Button("Show in Finder", systemImage: "folder") { app.showSaveFolder() }
                Button("Use the default folder", systemImage: "arrow.uturn.backward") {
                    app.library.changeSaveFolder(to: nil)
                }
                .disabled(app.settings.value.saveFolderPath == nil)
            }
        }
        .font(Theme.TextStyle.body)
        .disabled(app.recorder.isBusy)
    }
}

private struct TopicCard: View {
    let app: AppState
    let summary: TopicSummary

    @State private var isHovering = false

    private var isOpen: Bool { app.library.current?.folder.path == summary.folder.path }

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.m) {
            Image(systemName: summary.problem == nil ? "folder.fill" : "exclamationmark.triangle.fill")
                .font(Theme.TextStyle.heading)
                .foregroundStyle(summary.problem == nil ? Theme.Palette.accentInk : Theme.Palette.warning)
                .frame(width: Theme.Control.dockButton, height: Theme.Control.dockButton)
                .background(Theme.Palette.accentSoft, in: RoundedRectangle(cornerRadius: Theme.Corner.medium))
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(summary.name)
                    .font(Theme.TextStyle.heading)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(summary.problem ?? counts)
                    .foregroundStyle(summary.problem == nil ? Theme.Palette.textSecondary : Theme.Palette.warning)
                    .lineLimit(2)
                if summary.problem == nil {
                    Text(changed)
                        .foregroundStyle(Theme.Palette.textTertiary)
                        .lineLimit(1)
                }
            }
            .font(Theme.TextStyle.caption)
            Spacer(minLength: 0)
            IconMenu(label: "More") {
                Button("Show in Finder", systemImage: "folder") { app.system.revealInFinder(summary.folder) }
            }
        }
        .padding(Theme.Spacing.m)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardBackground(
            corner: Theme.Corner.large,
            border: isOpen ? Theme.Palette.accent : (isHovering ? Theme.Palette.textTertiary : Theme.Palette.border)
        )
        .contentShape(Rectangle())
        .onTapGesture { open() }
        .onHover { isHovering = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(isOpen ? "\(summary.name), open" : summary.name)
        .accessibilityAction(named: "Open") { open() }
        .themeAnimation(Theme.Motion.quick, value: isHovering)
    }

    private func open() {
        Task {
            if await app.library.open(summary.folder) { app.screen = .editor }
        }
    }

    private var counts: String {
        let sections = summary.sectionCount == 1 ? "1 section" : "\(summary.sectionCount) sections"
        let takes = summary.takeCount == 1 ? "1 take" : "\(summary.takeCount) takes"
        return "\(sections) · \(takes)"
    }

    private var changed: String {
        "Changed \(summary.updatedAt.formatted(.relative(presentation: .named)))"
    }
}
