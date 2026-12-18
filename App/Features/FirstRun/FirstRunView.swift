import SwiftUI

/// Shown before the first Wallet or Sure connection: an intro with one
/// button, then the choice of where the person's money lives. The lake gives
/// way to setup's sky as the choice slides in.
struct FirstRunView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  var store: FirstRunStore
  var showsWalletChoice = true

  var body: some View {
    ZStack {
      switch store.step {
      case .intro:
        FirstRunIntroPage(
          copy: store.copy,
          showcase: store.market.showcase,
          configuration: store.configuration,
          start: { withAnimation(stepAnimation) { store.showChoices() } }
        )
        .environment(\.colorScheme, .dark)
        .transition(transition(from: .leading))
      case .choosing:
        FirstRunChooserPage(
          copy: store.copy,
          choices: store.choices.filter { showsWalletChoice || $0.kind != .wallet },
          isBusy: store.isBusy,
          back: { withAnimation(stepAnimation) { store.back() } },
          choose: { kind in Task { await store.choose(kind) } },
          revealWallet: { withAnimation { store.revealWallet() } }
        )
        .transition(transition(from: .trailing))
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background {
      GeometryReader { proxy in
        FirstRunBackdrop(isDimmed: store.step == .choosing)
          .frame(width: proxy.size.width, height: proxy.size.height)
          .clipped()
        // The lake belongs to the welcome; the sky comes in with the choice.
        if store.step == .choosing {
          SetupCanvas(sky: .forest).transition(.opacity)
        }
      }
      .ignoresSafeArea()
    }
    .background(FirstRunPalette.night)
    .task { _ = await SureSkyRenderer.preparation.value }
    // The lake is a dark photo; the choice follows the device.
    .preferredColorScheme(store.step == .intro ? .dark : deviceScheme)
    .sensoryFeedback(.selection, trigger: store.step)
    #if DEBUG
    .overlay(alignment: .topTrailing) { if showsWalletChoice { FirstRunDesignMenu(store: store) } }
    #endif
  }

  /// The device's own appearance. Handing back `nil` after `.dark` leaves the
  /// cover dark, so the choice names the scheme it wants.
  private var deviceScheme: ColorScheme? {
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    return scene?.screen.traitCollection.userInterfaceStyle == .light ? .light : .dark
  }

  private var stepAnimation: Animation? {
    reduceMotion ? nil : .smooth(duration: 0.3)
  }

  private func transition(from edge: Edge) -> AnyTransition {
    reduceMotion ? .identity : .move(edge: edge)
  }
}
