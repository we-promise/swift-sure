import SwiftUI

/// A step's main button: solid ink, full width, with a spinner while it works.
struct SetupPrimaryButton: View {
  @Environment(\.isEnabled) private var isEnabled
  var title: LocalizedStringKey
  var isBusy = false
  var action: () -> Void

  var body: some View {
    Button(action: action) {
      ZStack {
        Text(title).opacity(isBusy ? 0 : 1)
        if isBusy { ProgressView().tint(SetupPalette.onInk) }
      }
      .font(SureTheme.bodyStrong)
      .frame(maxWidth: .infinity, minHeight: 56)
      .contentShape(.rect)
    }
    .buttonStyle(SetupPrimaryButtonStyle())
    // Busy keeps its full colour; only a button that cannot be used fades.
    .opacity(isEnabled || isBusy ? 1 : 0.4)
    .accessibilityValue(isBusy ? Text("Working") : Text(""))
  }
}

private struct SetupPrimaryButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(SetupPalette.onInk)
      .background(
        SetupPalette.ink.opacity(configuration.isPressed ? 0.88 : 1),
        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
      )
      .scaleEffect(configuration.isPressed ? 0.98 : 1)
      .animation(.spring(duration: 0.2), value: configuration.isPressed)
  }
}

/// The way past a step without doing it: text only, so it stays second.
struct SetupQuietButton: View {
  var title: LocalizedStringKey
  var action: () -> Void

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(SureTheme.body)
        .foregroundStyle(SetupPalette.ink.opacity(0.7))
        .frame(maxWidth: .infinity, minHeight: 48)
        .contentShape(.rect)
    }
    .buttonStyle(.plain)
  }
}

/// A sign-in provider or other second-rank button: glass, full width.
struct SetupGlassButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(SureTheme.bodyStrong)
      .foregroundStyle(SetupPalette.ink)
      .frame(maxWidth: .infinity, minHeight: 52)
      .background(
        configuration.isPressed ? SetupPalette.pressedControl : SetupPalette.control,
        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
      )
      .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(SetupPalette.ink.opacity(0.12)) }
      .opacity(isEnabled ? 1 : 0.45)
      .contentShape(.rect)
  }
}

private struct SetupFieldModifier: ViewModifier {
  var isFocused: Bool

  func body(content: Content) -> some View {
    content
      .textFieldStyle(.plain)
      .font(SureTheme.body)
      .foregroundStyle(SetupPalette.ink)
      .tint(SetupPalette.accent)
      .padding(.horizontal, 16)
      .frame(minHeight: 56)
      .background(SetupPalette.control, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
          .strokeBorder(isFocused ? SetupPalette.accent : SetupPalette.ink.opacity(0.12), lineWidth: isFocused ? 1.5 : 1)
      }
  }
}

extension View {
  /// Setup's text field: glass, with a green edge while it has focus.
  func setupField(isFocused: Bool) -> some View { modifier(SetupFieldModifier(isFocused: isFocused)) }
}

/// What went wrong on a step, under the control it belongs to.
struct SetupProblem: View {
  var message: String

  var body: some View {
    Label(message, systemImage: "exclamationmark.circle.fill")
      .font(SureTheme.small)
      .foregroundStyle(SetupPalette.problem)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
  }
}
