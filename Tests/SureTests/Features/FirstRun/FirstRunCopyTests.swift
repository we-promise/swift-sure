import Foundation
import Testing
@testable import Sure

@Suite("First-run copy and configuration")
struct FirstRunCopyTests {
  @Test("The card waits for the copy, then the curve and each category appear in order")
  func showcaseTiming() {
    let steps = FirstRunShowcaseStage.Reveal.steps(count: 3, reduceMotion: false)
    #expect(steps.map(\.reveal) == [.card, .curve, .categories(1), .categories(2), .categories(3)])
    #expect(steps.first?.wait == .milliseconds(450))
    #expect(steps.allSatisfy { $0.wait > .zero })
    #expect(steps.reduce(Duration.zero) { $0 + $1.wait } == .milliseconds(1_600))
  }

  @Test("Reduce Motion skips all timed stages")
  func staticShowcase() {
    #expect(FirstRunShowcaseStage.Reveal.steps(count: 3, reduceMotion: true).isEmpty)
  }

  @Test("Every region has complete copy for the intro and all three choices")
  func completeCopy() {
    let offers: [FirstRunServerOffer] = [
      .included, .unknown, .subscription(monthlyPrice: "$0.99", trial: "1 week"), .subscription(monthlyPrice: "$0.99", trial: nil)
    ]
    for region in FirstRunRegion.allCases {
      let copy = FirstRunCopy.make(market: .market(for: region))
      var texts = [copy.introTitle, copy.introBody, copy.introAction,
        copy.chooserTitle, copy.chooserBody, copy.back]
      for walletAvailable in [true, false] {
        for offer in offers {
          for choice in copy.choices(walletAvailable: walletAvailable, walletDeclined: false, serverOffer: offer) {
            texts += [choice.title, choice.badge, choice.detail, choice.note].compactMap { $0 }
            #expect(choice.isEnabled == !choice.accessibilityHint.isEmpty)
          }
        }
      }
      for text in texts {
        #expect(!text.isEmpty)
        #expect(!text.contains("first_run."))
        #expect(!text.contains("%@"))
      }
    }
  }

  @Test("The server choice quotes the App Store's price and trial, never a fixed one")
  func serverPricing() throws {
    let copy = FirstRunCopy.make(market: .standard)
    func server(_ offer: FirstRunServerOffer) throws -> FirstRunChoice {
      try #require(copy.choices(walletAvailable: true, walletDeclined: false, serverOffer: offer).first { $0.kind == .server })
    }
    let trial = try server(.subscription(monthlyPrice: "€1,19", trial: "2 weeks"))
    #expect(trial.badge.contains("2 weeks"))
    #expect(trial.note == nil)

    let priceOnly = try server(.subscription(monthlyPrice: "€1,19", trial: nil))
    #expect(priceOnly.note?.contains("€1,19") == true)
    let unknown = try server(.unknown)
    let included = try server(.included)
    #expect(priceOnly.badge == unknown.badge)
    for choice in [unknown, included] {
      #expect(choice.note?.contains("0.99") == false)
      #expect(choice.isEnabled)
    }
    #expect(included.accessibilityHint != unknown.accessibilityHint)
  }

  @Test("Wallet is free when available, and explains itself when it is not")
  func walletChoice() throws {
    let copy = FirstRunCopy.make(market: .standard)
    func wallet(available: Bool, declined: Bool = false) throws -> FirstRunChoice {
      try #require(copy.choices(walletAvailable: available, walletDeclined: declined, serverOffer: .unknown).first)
    }
    let available = try wallet(available: true)
    let unavailable = try wallet(available: false)
    #expect(available.kind == .wallet)
    #expect(available.isEnabled)
    #expect(!unavailable.isEnabled)
    #expect(unavailable.badge != available.badge)
    #expect(unavailable.note?.contains(copy.walletProducts) == true)
    let declined = try wallet(available: true, declined: true)
    #expect(declined.isEnabled)
    #expect(declined.note != available.note)
  }

  @Test("English and Spanish first-run resources include text and formatted copy")
  func localizedResources() throws {
    let resources = try #require(Bundle.main.resourceURL)
    let english = try strings(at: resources.appendingPathComponent("en.lproj/FirstRun.strings"))
    let spanish = try strings(at: resources.appendingPathComponent("es.lproj/FirstRun.strings"))

    #expect(english["first_run.chooser.title"] == "Where’s your money?")
    #expect(spanish["first_run.chooser.title"] == "¿Dónde está tu dinero?")
    #expect(Set(english.keys) == Set(spanish.keys))
    let spanishFormat = try #require(spanish["first_run.choice.server.price.note"])
    #expect(String(format: spanishFormat, locale: Locale(identifier: "es_ES"), "0,99 €") == "0,99 € al mes.")
    let ordered = try #require(spanish["first_run.showcase.less_than"])
    #expect(String(format: ordered, locale: Locale(identifier: "es_ES"), "212 €", "agosto") == "212 € menos que en agosto")
  }

  private func strings(at url: URL) throws -> [String: String] {
    let data = try Data(contentsOf: url)
    return try #require(PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: String])
  }

  @Test("The Wallet choice names the market's Wallet sources")
  func walletSourcesInterpolated() throws {
    var market = FirstRunMarket.standard
    market.walletSources = "Monzo and Barclaycard"
    let copy = FirstRunCopy.make(market: market)
    let wallet = try #require(copy.choices(walletAvailable: true, walletDeclined: false, serverOffer: .unknown).first)
    #expect(wallet.detail.contains("Monzo and Barclaycard"))
  }

  @Test("Regions resolve from the device locale")
  func regionFromLocale() {
    #expect(FirstRunRegion(locale: Locale(identifier: "en_US")) == .unitedStates)
    #expect(FirstRunRegion(locale: Locale(identifier: "en_GB")) == .unitedKingdom)
    #expect(FirstRunRegion(locale: Locale(identifier: "es_ES")) == .other)
  }

  @Test("Launch-argument overrides win over the locale; unknown values are ignored")
  func overrides() {
    let calendar = Calendar(identifier: .gregorian)
    let now = ISO8601DateFormatter().date(from: "2026-09-24T12:00:00Z")!
    let locale = Locale(identifier: "en_US")
    let overridden = FirstRunConfiguration.resolve(
      preferences: PreferencesStub(region: "UK"), locale: locale, calendar: calendar, now: now
    )
    #expect(overridden.region == .unitedKingdom)

    let fallback = FirstRunConfiguration.resolve(
      preferences: PreferencesStub(region: "Mars"), locale: locale, calendar: calendar, now: now
    )
    #expect(fallback.region == .unitedStates)
    #expect(fallback.currentMonth == "September")
    #expect(fallback.previousMonth == "August")
  }

  @Test("The showcase curve passes exactly through the design's checkpoints")
  func showcaseCurve() throws {
    let curve = FirstRunShowcase.standard.curve
    #expect(curve.current.count == 23)
    #expect(curve.previous.count == 30)
    let currentLast = try #require(curve.current.last)
    #expect(abs(currentLast - NSDecimalNumber(decimal: curve.currentTotal).doubleValue) < 0.001)
    #expect(abs(curve.previous[22] - NSDecimalNumber(decimal: curve.previousSameDayTotal).doubleValue) < 0.001)
    #expect(zip(curve.current, curve.current.dropFirst()).allSatisfy { $0 <= $1 })
    #expect(curve.delta == Decimal(string: "212.20"))
  }

  @Test("Showcase categories are ranked and never add up to more than the month's spending")
  func showcaseCategories() throws {
    let showcase = FirstRunShowcase.standard
    let amounts = showcase.categories.map(\.amount)
    #expect(amounts == amounts.sorted(by: >))
    #expect(amounts.reduce(0, +) <= showcase.curve.currentTotal)
    let first = try #require(showcase.categories.first)
    let last = try #require(showcase.categories.last)
    #expect(showcase.share(of: first) == 1)
    let smallest = showcase.share(of: last)
    #expect(smallest > 0 && smallest < 1)
  }
}

private struct PreferencesStub: FirstRunPreferences {
  var region: String?
  func hasCompletedFirstRun() -> Bool { false }
  func setHasCompletedFirstRun(_ completed: Bool) {}
  func regionOverride() -> String? { region }
  func alwaysShowsFirstRun() -> Bool { false }
}
