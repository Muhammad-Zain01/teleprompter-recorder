import SwiftUI
import TeleprompterCore

/// B3: paste a whole outline and see the sections before adding them.
struct PasteOutlineSheet: View {
    let onAdd: ([Outline.ParsedSection]) -> Void

    @State private var text = ""
    @Environment(\.dismiss) private var dismiss

    private var parsed: [Outline.ParsedSection] { Outline.parse(text) }

    var body: some View {
        SheetFrame(title: "Paste outline") {
            Text("Each line that starts with “## ” begins a new section. New sections are added at the end.")
                .font(Theme.TextStyle.body)
                .foregroundStyle(Theme.Palette.textSecondary)
            ThemeTextEditor(text: $text, placeholder: "## Hook\n- First point\n\n## Problem", label: "Outline")
                .frame(height: Theme.Layout.sheetEditorHeight)
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    ForEach(Array(parsed.enumerated()), id: \.offset) { index, section in
                        let count = Outline.bullets(in: section.body).count
                        Text("\(index + 1). \(section.title) (\(count == 1 ? "1 line" : "\(count) lines"))")
                    }
                }
                .font(Theme.TextStyle.body)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: Theme.Layout.sheetListHeight)
        } buttons: {
            Button("Cancel") { dismiss() }
                .buttonStyle(.theme(.secondary))
                .keyboardShortcut(.cancelAction)
            Button(parsed.count == 1 ? "Add 1 section" : "Add \(parsed.count) sections") {
                onAdd(parsed)
                dismiss()
            }
            .buttonStyle(.theme(.primary))
            .disabled(parsed.isEmpty)
        }
    }
}
