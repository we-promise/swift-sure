import SwiftUI

/// The app's own confirmation, in place of the system's dialog: what will
/// happen, the button that does it, and a way out. It is as tall as its words.
struct ConfirmSheet: View {
  var title: LocalizedStringKey
  var message: LocalizedStringKey
  var action: LocalizedStringKey
  var isDestructive = true
  var confirm: () -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var height: CGFloat = 260

  var body: some View {
    // Measure the full explanation, even when it is taller than the sheet.
    ScrollView { content }
      .scrollBounceBehavior(.basedOnSize)
  }

  private var content: some View {
    VStack(alignment: .leading, spacing: 24) {
      VStack(alignment: .leading, spacing: 8) {
        Text(title)
          .font(SureTheme.section)
          .foregroundStyle(SureTheme.text)
          .accessibilityAddTraits(.isHeader)
        Text(message)
          .font(SureTheme.body)
          .foregroundStyle(SureTheme.muted)
          .fixedSize(horizontal: false, vertical: true)
      }
      VStack(spacing: 10) {
        Button(action) {
          dismiss()
          confirm()
        }
        .buttonStyle(SheetButtonStyle(
          fill: isDestructive ? SureTheme.negative : SureTheme.primary,
          ink: isDestructive ? .white : SureTheme.onPrimary
        ))
        Button("Cancel") { dismiss() }
          .buttonStyle(SheetButtonStyle(fill: SureTheme.raised, ink: SureTheme.text))
      }
    }
    .padding(24)
    .frame(maxWidth: .infinity, alignment: .leading)
    .sheetHeight($height)
  }
}

/// A full-width button for the bottom of a sheet.
struct SheetButtonStyle: ButtonStyle {
  var fill: Color
  var ink: Color
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(SureTheme.bodyStrong)
      .foregroundStyle(ink)
      .frame(maxWidth: .infinity, minHeight: 52)
      .background(fill, in: .rect(cornerRadius: 16))
      .contentShape(.rect(cornerRadius: 16))
      .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
  }
}

extension View {
  /// Makes a sheet as tall as what is in it.
  func sheetHeight(_ height: Binding<CGFloat>) -> some View {
    onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height.wrappedValue = $0 }
      .presentationDetents([.height(height.wrappedValue)])
      .presentationDragIndicator(.visible)
      .presentationBackground(SureTheme.surface)
  }
}
