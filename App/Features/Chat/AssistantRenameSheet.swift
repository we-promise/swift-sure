import SwiftUI

/// Gives a chat a new name.
struct AssistantRenameSheet: View {
  var current: String
  var save: (String) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var title: String
  @State private var height: CGFloat = 280
  @FocusState private var isFocused: Bool

  init(current: String, save: @escaping (String) -> Void) {
    self.current = current
    self.save = save
    _title = State(initialValue: current)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      Text("Rename chat")
        .font(SureTheme.section)
        .foregroundStyle(SureTheme.text)
        .accessibilityAddTraits(.isHeader)
      TextField("Name", text: $title, axis: .vertical)
        .font(SureTheme.body)
        .lineLimit(1...3)
        .textFieldStyle(.plain)
        .focused($isFocused)
        .submitLabel(.done)
        .onSubmit(commit)
        .accessibilityIdentifier("assistant-rename-field")
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(SureTheme.raised, in: .rect(cornerRadius: 16))
      VStack(spacing: 10) {
        Button("Save", action: commit)
          .buttonStyle(SheetButtonStyle(fill: SureTheme.chat, ink: SureTheme.onChat))
          .disabled(trimmed.isEmpty || trimmed == current)
        Button("Cancel") { dismiss() }
          .buttonStyle(SheetButtonStyle(fill: SureTheme.raised, ink: SureTheme.text))
      }
    }
    .padding(24)
    .frame(maxWidth: .infinity, alignment: .leading)
    .sheetHeight($height)
    .onAppear { isFocused = true }
  }

  private var trimmed: String {
    title.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private func commit() {
    guard !trimmed.isEmpty, trimmed != current else { return }
    dismiss()
    save(trimmed)
  }
}
