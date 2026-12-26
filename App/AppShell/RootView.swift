import SwiftUI
import TeleprompterCore

/// The content of the main window: sidebar on the left, the chosen screen on the right.
struct RootView: View {
    @Bindable var app: AppState

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(app: app)
                .frame(width: Theme.Layout.sidebarWidth)
            screen
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // The title bar is hidden, so leave a little room under the window's top edge.
                .padding(.top, Theme.Spacing.m)
        }
        .frame(
            minWidth: Theme.WindowSize.minimum.width,
            maxWidth: .infinity,
            minHeight: Theme.WindowSize.minimum.height,
            maxHeight: .infinity
        )
        .foregroundStyle(Theme.Palette.textPrimary)
        .background(Theme.Palette.background)
        .ignoresSafeArea()
        .alert(
            app.alert?.title ?? "",
            isPresented: Binding(get: { app.alert != nil }, set: { if !$0 { app.alert = nil } }),
            presenting: app.alert
        ) { _ in
            Button("OK") {}
        } message: { alert in
            Text(alert.message)
        }
    }

    @ViewBuilder private var screen: some View {
        switch app.screen {
        case .home: HomeView(app: app)
        case .editor: EditorView(app: app)
        case .record: RecordView(app: app)
        }
    }
}

private struct Sidebar: View {
    let app: AppState

    @State private var isNaming = false

    private var library: TopicLibrary { app.library }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            brand
            VStack(spacing: Theme.Spacing.xxs) {
                ForEach(AppScreen.allCases) { screen in
                    NavRow(
                        screen: screen, isSelected: app.screen == screen,
                        showsLive: screen == .record && app.recorder.isBusy
                    ) { app.screen = screen }
                }
            }
            topics
            // The Record screen has the same buttons, only bigger.
            if app.screen != .record { RecordingDock(app: app) }
            footer
        }
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.top, Theme.Layout.titleBarInset)
        .padding(.bottom, Theme.Spacing.m)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.Palette.sidebar)
        .overlay(alignment: .trailing) {
            Rectangle().fill(Theme.Palette.border).frame(width: Theme.Stroke.hairline)
        }
        .sheet(isPresented: $isNaming) {
            NewTopicSheet(app: app)
        }
    }

    private var brand: some View {
        HStack(spacing: Theme.Spacing.s) {
            Image("Logo")
                .resizable()
                .interpolation(.high)
                .frame(width: Theme.Layout.logoSize, height: Theme.Layout.logoSize)
                .shadow(color: Theme.Shadow.card, radius: Theme.Stroke.focus, y: Theme.Stroke.hairline)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text("Teleprompter").font(Theme.TextStyle.brand)
                Text("Recorder")
                    .font(Theme.TextStyle.caption)
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
        }
        .padding(.horizontal, Theme.Spacing.xs)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Topics

    private var topics: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            HStack {
                Text("Your topics")
                    .font(Theme.TextStyle.sectionLabel)
                    .foregroundStyle(Theme.Palette.textSecondary)
                Spacer()
                IconButton(systemName: "plus", label: "New topic") { isNaming = true }
                    .disabled(app.recorder.isBusy)
            }
            .padding(.horizontal, Theme.Spacing.xs)

            if library.summaries.isEmpty {
                Text("No topics yet. Press + to make one.")
                    .font(Theme.TextStyle.caption)
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .padding(.horizontal, Theme.Spacing.xs)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    VStack(spacing: Theme.Spacing.xxs) {
                        ForEach(library.summaries) { TopicRow(app: app, summary: $0) }
                    }
                }
                .scrollIndicators(.never)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    // MARK: - Bottom

    private var footer: some View {
        HStack(spacing: Theme.Spacing.xs) {
            SettingsLink {
                Label("Settings", systemImage: "gearshape")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.theme(.ghost))
            IconButton(systemName: "folder", label: "Show the save folder in Finder") { app.showSaveFolder() }
        }
    }
}

/// One screen in the sidebar.
private struct NavRow: View {
    let screen: AppScreen
    let isSelected: Bool
    /// A red dot on Record while a take is running.
    let showsLive: Bool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: screen.systemImage)
                    .symbolVariant(isSelected ? .fill : .none)
                    .font(Theme.TextStyle.body)
                    .foregroundStyle(isSelected ? Theme.Palette.accentInk : Theme.Palette.textSecondary)
                    .frame(width: Theme.Control.navIcon, height: Theme.Control.navIcon)
                Text(screen.title).font(Theme.TextStyle.bodyStrong)
                Spacer(minLength: 0)
                if showsLive {
                    Circle()
                        .fill(Theme.Palette.record)
                        .frame(width: Theme.Control.statusDot, height: Theme.Control.statusDot)
                        .accessibilityLabel("Recording")
                }
            }
            .padding(Theme.Spacing.xs)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: Theme.Corner.medium)
                        .fill(Theme.Palette.surface)
                        .shadow(color: Theme.Shadow.card, radius: Theme.Shadow.cardRadius / 2, y: Theme.Shadow.cardY / 2)
                } else if isHovering {
                    RoundedRectangle(cornerRadius: Theme.Corner.medium).fill(Theme.Palette.surfaceHover)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .themeAnimation(Theme.Motion.quick, value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A topic in the sidebar. Click to open it.
private struct TopicRow: View {
    let app: AppState
    let summary: TopicSummary

    @State private var isHovering = false

    private var isOpen: Bool { app.library.current?.folder.path == summary.folder.path }

    var body: some View {
        Button {
            Task {
                if await app.library.open(summary.folder) { app.screen = .editor }
            }
        } label: {
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: summary.problem == nil ? "folder" : "exclamationmark.triangle")
                    .symbolVariant(isOpen ? .fill : .none)
                    .foregroundStyle(isOpen ? Theme.Palette.accentInk : Theme.Palette.textSecondary)
                    .frame(width: Theme.Control.navIcon)
                Text(summary.name)
                    .font(isOpen ? Theme.TextStyle.bodyStrong : Theme.TextStyle.body)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .padding(.vertical, Theme.Spacing.xs)
            .padding(.horizontal, Theme.Spacing.xs)
            .background(
                isOpen ? Theme.Palette.accentSoft : (isHovering ? Theme.Palette.surfaceHover : .clear),
                in: RoundedRectangle(cornerRadius: Theme.Corner.small)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help(summary.problem ?? summary.folder.path(percentEncoded: false))
        .contextMenu {
            Button("Show in Finder", systemImage: "folder") { app.system.revealInFinder(summary.folder) }
        }
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }
}

/// Record, pause and the two floating windows, from the other screens (H3, H5).
private struct RecordingDock: View {
    let app: AppState

    private var recorder: RecordingCoordinator { app.recorder }
    private var status: RecordingStatus { RecordingStatus(app: app) }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            HStack(spacing: Theme.Spacing.s) {
                LiveDot(color: status.color, isPulsing: status.badge == .recording)
                Text(recorder.isBusy ? status.phaseText : status.target)
                    .font(Theme.TextStyle.bodyStrong)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                if recorder.isBusy {
                    Text(status.timeText).font(Theme.TextStyle.bodyStrong.monospacedDigit())
                }
            }
            HStack(spacing: Theme.Spacing.s) {
                DockRecordButton(isRecording: recorder.isBusy) { recorder.toggle() }
                    .disabled(status.isSaving || (!recorder.isBusy && !recorder.canStart))
                if status.isRunning {
                    RoundButton(
                        systemName: status.isPaused ? "play.fill" : "pause.fill",
                        label: status.isPaused ? "Resume recording" : "Pause recording",
                        kind: status.isPaused ? .primary : .plain
                    ) { recorder.togglePause() }
                    .disabled(!status.canTogglePause)
                }
                Spacer(minLength: 0)
                FloatingWindowButtons(app: app)
            }
        }
        .padding(Theme.Spacing.m)
        .cardBackground(corner: Theme.Corner.large)
        .themeAnimation(value: status.phaseText)
    }
}

private struct DockRecordButton: View {
    let isRecording: Bool
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(Theme.Palette.record)
                RoundedRectangle(cornerRadius: isRecording ? Theme.Spacing.xxs : Theme.Control.dockRecord / 2)
                    .fill(Theme.Palette.onRecord)
                    .frame(
                        width: isRecording ? Theme.Spacing.m : Theme.Spacing.l,
                        height: isRecording ? Theme.Spacing.m : Theme.Spacing.l
                    )
            }
            .frame(width: Theme.Control.dockRecord, height: Theme.Control.dockRecord)
            .opacity(isEnabled ? 1 : Theme.Opacity.disabled)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .themeAnimation(value: isRecording)
        .help(isRecording ? "Stop and save" : "Record a new take")
        .accessibilityLabel(isRecording ? "Stop and save" : "Record a new take")
    }
}

/// Asks for a topic name and shows which folder it makes.
struct NewTopicSheet: View {
    let app: AppState

    var body: some View {
        NameSheet(
            title: "New topic", actionTitle: "Create",
            note: { name in
                let folder = FileNaming.folderName(for: name.isEmpty ? "Untitled topic" : name)
                return "Makes the folder “\(folder)” in \(app.settings.value.saveFolder.path(percentEncoded: false))"
            }
        ) { name in
            Task {
                if await app.library.create(named: name) { app.screen = .editor }
            }
        }
    }
}

#if DEBUG
#Preview {
    RootView(app: .preview())
        .preferredColorScheme(.light)
}
#endif
