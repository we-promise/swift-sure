import SwiftUI

/// A glass row for one way to start: icon, title with a price tag, and where
/// the data lives or what it costs.
struct FirstRunChoiceRow: View {
  var choice: FirstRunChoice
  /// This row's own request is running.
  var isBusy: Bool
  /// Another request is running; taps are ignored without greying the row.
  var isLocked: Bool
  var action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 14) {
        icon
        VStack(alignment: .leading, spacing: 3) {
          title
          Text(choice.detail)
          if choice.kind != .demo { badge }
          if let note = choice.note { Text(note) }
        }
        .font(.subheadline)
        .foregroundStyle(SetupPalette.ink.opacity(0.72))
        .multilineTextAlignment(.leading)
        Spacer(minLength: 8)
        if isBusy {
          ProgressView().tint(SetupPalette.ink)
        } else if choice.isEnabled {
          Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(SetupPalette.ink.opacity(0.5))
            .accessibilityHidden(true)
        }
      }
      .padding(14)
      .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
      .background(SetupPalette.panel.opacity(choice.kind == .demo ? 0.7 : 0.9), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
          .stroke(SetupPalette.ink.opacity(0.14))
      }
      .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
    .buttonStyle(FirstRunRowButtonStyle())
    .disabled(!choice.isEnabled)
    .allowsHitTesting(!isLocked)
    .opacity(choice.isEnabled ? 1 : 0.6)
    .accessibilityElement(children: .combine)
    .accessibilityHint(choice.accessibilityHint)
  }

  private var title: some View {
    Text(choice.title)
      .font(.headline)
      .foregroundStyle(SetupPalette.ink)
  }

  private var badge: some View {
    let isFree = choice.kind == .wallet && choice.isEnabled
    return Text(choice.badge)
      .font(.caption2.weight(.bold))
      .textCase(.uppercase)
      .tracking(0.4)
      .foregroundStyle(isFree ? Color.white : SetupPalette.ink)
      .padding(.horizontal, 7)
      .padding(.vertical, 3)
      .background(isFree ? AnyShapeStyle(FirstRunPalette.green) : AnyShapeStyle(SetupPalette.ink.opacity(0.16)), in: Capsule())
      .fixedSize()
  }

  @ViewBuilder
  private var icon: some View {
    switch choice.kind {
    case .wallet:
      Image("AppleWallet")
        .resizable()
        .scaledToFit()
        .frame(width: 44, height: 44)
        .saturation(choice.isEnabled ? 1 : 0)
        .accessibilityHidden(true)
    case .server:
      Image("SureLogo")
        .resizable()
        .scaledToFit()
        .frame(width: 44, height: 44)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .accessibilityHidden(true)
    case .demo:
      Image(systemName: "play.fill")
        .frame(width: 44, height: 44)
        .background(FirstRunPalette.bright.opacity(0.18), in: .rect(cornerRadius: 12))
        .accessibilityHidden(true)
    }
  }
}

private struct FirstRunRowButtonStyle: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .brightness(configuration.isPressed ? 0.08 : 0)
      .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
      .animation(reduceMotion ? nil : .spring(duration: 0.26, bounce: 0.24), value: configuration.isPressed)
  }
}
