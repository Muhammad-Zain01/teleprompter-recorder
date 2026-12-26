import SwiftUI

/// Asks for a name: for a new topic, or to rename one.
struct NameSheet: View {
    let title: String
    let actionTitle: String
    var initialName = ""
    var placeholder = "Topic name, for example RAG Part 1"
    /// A line under the field, for example where the folder goes.
    var note: ((String) -> String)?
    /// Renaming a take may clear its name, to go back to "Take 3".
    var allowsEmpty = false
    let onSubmit: (String) -> Void

    @State private var name = ""
    @Environment(\.dismiss) private var dismiss

    private var isValid: Bool { allowsEmpty || !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        SheetFrame(title: title) {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                ThemeTextField(placeholder: placeholder, text: $name)
                    .onSubmit(submit)
                if let note {
                    Text(note(name))
                        .font(Theme.TextStyle.caption)
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .lineLimit(2)
                        .truncationMode(.middle)
                }
            }
        } buttons: {
            Button("Cancel") { dismiss() }
                .buttonStyle(.theme(.secondary))
                .keyboardShortcut(.cancelAction)
            Button(actionTitle, action: submit)
                .buttonStyle(.theme(.primary))
                .disabled(!isValid)
        }
        .onAppear { name = initialName }
    }

    private func submit() {
        guard isValid else { return }
        dismiss()
        onSubmit(name)
    }
}
