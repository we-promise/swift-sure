import SwiftUI

/// Privacy mode: every amount on screen is blurred, so the app can be used
/// where someone else can see it. The rest of the screen stays readable.
///
/// It only changes what is drawn. Amounts are still read, sent and spoken
/// by VoiceOver as before; the person chose to hear them.
enum PrivacyMode {
  /// A view-only preference: the app root reads it into `\.hidesAmounts`,
  /// and the two switches (Home's toolbar, Settings) write it.
  static let storageKey = "privacyModeHidesAmounts"
}

extension EnvironmentValues {
  /// True while privacy mode is on.
  @Entry var hidesAmounts = false
}

extension View {
  /// Blurs this view while privacy mode is on. Put it on anything that
  /// shows an amount, a balance, a price or a chart's value axis.
  func amountPrivacy(_ isAmount: Bool = true) -> some View {
    modifier(AmountPrivacyModifier(isAmount: isAmount))
  }
}

private struct AmountPrivacyModifier: ViewModifier {
  var isAmount: Bool
  @Environment(\.hidesAmounts) private var hidesAmounts

  func body(content: Content) -> some View {
    content
      .blur(radius: hidesAmounts && isAmount ? 8 : 0)
      .animation(.spring(duration: 0.3), value: hidesAmounts)
  }
}

/// The eye in a screen's toolbar that turns privacy mode on and off.
struct PrivacyModeButton: View {
  @AppStorage(PrivacyMode.storageKey) private var hidesAmounts = false

  var body: some View {
    Button(
      hidesAmounts ? "Show amounts" : "Hide amounts",
      systemImage: hidesAmounts ? "eye.slash" : "eye"
    ) {
      hidesAmounts.toggle()
    }
    .sensoryFeedback(.selection, trigger: hidesAmounts)
    .accessibilityHint("Blurs every amount in the app")
  }
}
