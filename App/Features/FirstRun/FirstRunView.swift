import SwiftUI

/// Shown before the first Wallet or Sure connection: an intro with one
/// button, then the choice of where the person's money lives. The lake gives
/// way to setup's sky as the choice slides in.
struct FirstRunView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  var store: FirstRunStore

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
        .transition(transition(from: .leading))
      case .choosing:
        FirstRunChooserPage(
          copy: store.copy,
          choices: store.choices,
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
    .preferredColorScheme(.dark)
    .sensoryFeedback(.selection, trigger: store.step)
    #if DEBUG
    .overlay(alignment: .topTrailing) { FirstRunDesignMenu(store: store) }
    #endif
  }

  private var stepAnimation: Animation {
    reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.55, bounce: 0)
  }

  private func transition(from edge: Edge) -> AnyTransition {
    reduceMotion ? .opacity : .move(edge: edge).combined(with: .opacity)
  }
}
