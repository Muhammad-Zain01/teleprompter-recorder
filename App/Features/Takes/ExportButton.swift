import SwiftUI
import TeleprompterCore

/// "Export best takes", with a warning for sections that have none (I5–I8).
struct ExportButton: View {
    let app: AppState
    let onExported: (_ folder: URL, _ count: Int) -> Void

    @State private var skippedTitles: [String] = []
    @State private var isAskingAboutSkipped = false

    private var library: TopicLibrary { app.library }

    var body: some View {
        Button(library.isExporting ? "Exporting…" : "Export best takes") { prepare() }
            .buttonStyle(.theme(.primary))
            .disabled(library.isExporting || app.recorder.isBusy)
            .confirmationDialog("Some sections have no best take", isPresented: $isAskingAboutSkipped) {
                Button("Export without them") { export() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("These will be left out: \(skippedTitles.joined(separator: ", ")). "
                    + "The other files keep their section numbers.")
            }
    }

    private func prepare() {
        guard let topic = library.topic else { return }
        let plan = ExportPlan(topic: topic)
        if plan.items.isEmpty {
            app.report(ExportError.nothingToExport, title: "Nothing to export")
        } else if plan.sectionsWithoutBestTake.isEmpty {
            export()
        } else {
            skippedTitles = plan.sectionsWithoutBestTake.map(\.title)
            isAskingAboutSkipped = true
        }
    }

    private func export() {
        guard let topic = library.topic else { return }
        let count = ExportPlan(topic: topic).items.count
        Task {
            if let folder = await library.exportBestTakes() { onExported(folder, count) }
        }
    }
}
