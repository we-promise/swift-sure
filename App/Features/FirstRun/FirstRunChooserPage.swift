import SwiftUI

/// Second step: "Where's your money?" with one row per way to start.
struct FirstRunChooserPage: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  var copy: FirstRunCopy
  var choices: [FirstRunChoice]
  var isBusy: Bool
  var back: () -> Void
  var choose: (FirstRunChoice.Kind) -> Void
  /// Five taps on the Wallet row while it is tagged "Soon".
  var revealWallet: () -> Void = {}

  @State private var risen = false

  var body: some View {
    // Anchored to the bottom like the intro; scrolls only when large text or a
    // short screen leaves no room.
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        Text(copy.chooserTitle)
          .font(.largeTitle.weight(.medium))
          .tracking(-1.1)
          .minimumScaleFactor(0.7)
          .accessibilityAddTraits(.isHeader)
          .firstRunRise(risen, delay: 0, reduceMotion: reduceMotion)

        Text(copy.chooserBody)
          .font(.callout)
          .foregroundStyle(SetupPalette.ink.opacity(0.78))
          .padding(.bottom, 10)
          .firstRunRise(risen, delay: 0.06, reduceMotion: reduceMotion)

        VStack(spacing: 10) {
          ForEach(Array(choices.enumerated()), id: \.element.id) { index, choice in
            FirstRunChoiceRow(
              choice: choice,
              isBusy: isBusy && choice.kind == .wallet,
              isLocked: isBusy,
              action: { choose(choice.kind) }
            )
            // Outside the row's disabled state, so a held-back row still hears it.
            .onTapGesture(count: 5) {
              if choice.kind == .wallet, !choice.isEnabled { revealWallet() }
            }
            .firstRunRise(risen, delay: 0.12 + Double(index) * 0.06, reduceMotion: reduceMotion)
          }
        }
      }
      .foregroundStyle(SetupPalette.ink)
      .frame(maxWidth: 520, alignment: .leading)
      .padding(.horizontal, 24)
      .padding(.top, 72)
      .padding(.bottom, 24)
      .frame(maxWidth: .infinity)
    }
    .defaultScrollAnchor(.bottom)
    .scrollBounceBehavior(.basedOnSize)
    .overlay(alignment: .topLeading) { backButton }
    .onAppear { risen = true }
  }

  private var backButton: some View {
    Button(action: back) {
      Image(systemName: "chevron.left")
        .font(.body.weight(.semibold))
        .foregroundStyle(SetupPalette.ink)
        .frame(width: 44, height: 44)
        .background(.ultraThinMaterial, in: Circle())
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .disabled(isBusy)
    .accessibilityLabel(copy.back)
    .padding(.leading, 16)
    .padding(.top, 8)
  }
}
