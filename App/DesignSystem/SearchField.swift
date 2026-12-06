#if os(iOS)
import SwiftUI

/// The field the Search toolbar button opens, pinned above the screen's
/// content so it stays in reach however far the list has scrolled.
struct SearchField: View {
  @Binding var text: String
  var prompt: LocalizedStringKey
  var isFocused: FocusState<Bool>.Binding
  var cancel: () -> Void

  var body: some View {
    HStack(spacing: 12) {
      HStack(spacing: 8) {
        Image(systemName: "magnifyingglass")
          .font(SureTheme.glyph)
          .foregroundStyle(SureTheme.muted)
          .accessibilityHidden(true)
        TextField(prompt, text: $text)
          .font(SureTheme.body)
          .foregroundStyle(SureTheme.text)
          .textFieldStyle(.plain)
          .focused(isFocused)
          .submitLabel(.search)
          .autocorrectionDisabled()
          .accessibilityIdentifier("search-field")
          .onSubmit { isFocused.wrappedValue = false }
        if !text.isEmpty {
          Button("Clear search", systemImage: "xmark.circle.fill") {
            text = ""
            isFocused.wrappedValue = true
          }
          .labelStyle(.iconOnly)
          .font(SureTheme.glyph)
          .foregroundStyle(SureTheme.muted)
          .frame(width: 32, height: 44)
          .contentShape(.rect)
          .buttonStyle(.plain)
        }
      }
      .padding(.leading, 14)
      .padding(.trailing, text.isEmpty ? 14 : 4)
      .frame(minHeight: 44)
      .background(SureTheme.surface, in: .capsule)
      Button("Cancel", action: cancel)
        .font(SureTheme.body)
        .foregroundStyle(SureTheme.text)
        .frame(minHeight: 44)
        .buttonStyle(.plain)
    }
    .frame(maxWidth: 640)
    .frame(maxWidth: .infinity)
    .padding(.horizontal, SureTheme.margin)
    .padding(.vertical, 8)
    .background(SureTheme.ground)
    .onAppear { isFocused.wrappedValue = true }
  }
}
#endif
