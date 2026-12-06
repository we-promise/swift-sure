import SwiftUI

/// Asks for one name: a new tag, a new category, or a new name for a tag.
/// It stays up until the server has taken the name, and says why when it
/// has not.
struct NameEntrySheet: View {
  var title: LocalizedStringKey
  var placeholder: LocalizedStringKey = "Name"
  var current = ""
  var action: LocalizedStringKey = "Save"
  /// Returns why the name was not taken, or nil when it was.
  var save: (String) async -> String?

  @Environment(\.dismiss) private var dismiss
  @State private var name = ""
  @State private var height: CGFloat = 300
  @State private var isWorking = false
  @State private var errorMessage: String?
  @FocusState private var isFocused: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      Text(title)
        .font(SureTheme.section)
        .foregroundStyle(SureTheme.text)
        .accessibilityAddTraits(.isHeader)
      TextField(placeholder, text: $name)
        .font(SureTheme.body)
        .textFieldStyle(.plain)
        .focused($isFocused)
        .submitLabel(.done)
        .onSubmit(commit)
        .accessibilityIdentifier("name-entry-field")
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(SureTheme.raised, in: .rect(cornerRadius: 16))
      if let errorMessage { Notice(errorMessage) }
      VStack(spacing: 10) {
        Button(isWorking ? "Saving…" : action, action: commit)
          .buttonStyle(SheetButtonStyle(fill: SureTheme.primary, ink: SureTheme.onPrimary))
          .disabled(!canSave)
        Button("Cancel") { dismiss() }
          .buttonStyle(SheetButtonStyle(fill: SureTheme.raised, ink: SureTheme.text))
          .disabled(isWorking)
      }
    }
    .padding(24)
    .frame(maxWidth: .infinity, alignment: .leading)
    .sheetHeight($height)
    .interactiveDismissDisabled(isWorking)
    .onAppear {
      name = current
      isFocused = true
    }
  }

  private var trimmed: String {
    name.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private var canSave: Bool {
    !trimmed.isEmpty && trimmed != current && !isWorking
  }

  private func commit() {
    guard canSave else { return }
    let name = trimmed
    errorMessage = nil
    isWorking = true
    Task {
      let problem = await save(name)
      isWorking = false
      if let problem {
        errorMessage = problem
      } else {
        dismiss()
      }
    }
  }
}
