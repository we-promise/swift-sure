import Foundation

/// Resolves first-run copy from the FirstRun string catalog.
struct FirstRunCopy: Equatable, Sendable {
  var introTitle = Self.text("first_run.intro.title")
  var introBody = Self.text("first_run.intro.body")
  var introAction = Self.text("first_run.action.see_spending")
  var introFootnote = Self.text("first_run.intro.footnote")
  var chooserTitle = Self.text("first_run.chooser.title")
  var chooserBody = Self.text("first_run.chooser.body")
  var back = Self.text("first_run.action.back")
  /// Wallet sources named on the Wallet row, e.g. "Apple Card, Apple Cash and Savings".
  var walletSources: String
  /// Wallet products to add when this iPhone has none to share yet.
  var walletProducts: String

  static func make(market: FirstRunMarket) -> FirstRunCopy {
    FirstRunCopy(walletSources: market.walletSources, walletProducts: market.walletProducts)
  }

  /// The three ways to start, in the order they are listed.
  /// `walletComingSoon` wins over everything else known about Wallet.
  func choices(
    walletAvailable: Bool, walletDeclined: Bool, walletComingSoon: Bool = false, serverOffer: FirstRunServerOffer
  ) -> [FirstRunChoice] {
    [
      walletComingSoon ? walletSoon : wallet(available: walletAvailable, declined: walletDeclined),
      server(serverOffer), demo
    ]
  }

  private var walletSoon: FirstRunChoice {
    FirstRunChoice(
      kind: .wallet,
      title: Self.text("first_run.choice.wallet.title"),
      badge: Self.text("first_run.choice.wallet.soon.badge"),
      detail: Self.text("first_run.choice.wallet.soon.detail"),
      accessibilityHint: "",
      isEnabled: false
    )
  }

  private func wallet(available: Bool, declined: Bool) -> FirstRunChoice {
    guard available else {
      return FirstRunChoice(
        kind: .wallet,
        title: Self.text("first_run.choice.wallet.title"),
        badge: Self.text("first_run.choice.wallet.unavailable.badge"),
        detail: Self.text("first_run.choice.wallet.unavailable.detail"),
        note: Self.format("first_run.choice.wallet.unavailable.note", walletProducts),
        accessibilityHint: "",
        isEnabled: false
      )
    }
    return FirstRunChoice(
      kind: .wallet,
      title: Self.text("first_run.choice.wallet.title"),
      badge: Self.text("first_run.choice.wallet.badge"),
      detail: Self.format("first_run.choice.wallet.detail", walletSources),
      note: Self.text(declined ? "first_run.choice.wallet.declined.note" : "first_run.choice.wallet.note"),
      accessibilityHint: Self.text("first_run.accessibility.share_wallet")
    )
  }

  private func server(_ offer: FirstRunServerOffer) -> FirstRunChoice {
    let badge: String
    // A trial shows no price here: the badge says it is free to try and the
    // subscription screen gives the price before anything is bought.
    let note: String?
    var hint = Self.text("first_run.accessibility.subscribe")
    switch offer {
    case .included:
      badge = Self.text("first_run.choice.server.included.badge")
      note = Self.text("first_run.choice.server.included.note")
      hint = Self.text("first_run.accessibility.sign_in")
    case .subscription(_, let trial?):
      badge = Self.format("first_run.choice.server.trial.badge", trial)
      note = nil
    case .subscription(let price, nil):
      badge = Self.text("first_run.choice.server.badge")
      note = Self.format("first_run.choice.server.price.note", price)
    case .unknown:
      badge = Self.text("first_run.choice.server.badge")
      note = Self.text("first_run.choice.server.note")
    }
    return FirstRunChoice(
      kind: .server,
      title: Self.text("first_run.choice.server.title"),
      badge: badge,
      detail: Self.text("first_run.choice.server.detail"),
      note: note,
      accessibilityHint: hint
    )
  }

  private var demo: FirstRunChoice {
    FirstRunChoice(
      kind: .demo,
      title: Self.text("first_run.choice.demo.title"),
      badge: Self.text("first_run.choice.demo.badge"),
      detail: Self.text("first_run.choice.demo.detail"),
      accessibilityHint: Self.text("first_run.accessibility.open_demo")
    )
  }

  private static func text(_ key: String.LocalizationValue) -> String {
    String(localized: key, table: "FirstRun")
  }

  private static func format(_ key: String.LocalizationValue, _ argument: String) -> String {
    String(format: text(key), locale: .current, argument)
  }
}
