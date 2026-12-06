import Testing
@testable import Sure

@Suite("First-run Sure server offer")
struct FirstRunServerOfferTests {
  private let monthly = SubscriptionPlan(id: "monthly", price: "$0.99", isAnnual: false, trialDuration: "1 week")
  private let yearly = SubscriptionPlan(id: "yearly", price: "$9.99", isAnnual: true, trialDuration: "1 week")

  @Test("An active subscription or trial is shown as included, whatever the plans say")
  func included() {
    #expect(FirstRunServerOffer.resolve(hasAccess: true, plans: []) == .included)
    #expect(FirstRunServerOffer.resolve(hasAccess: true, plans: [yearly, monthly]) == .included)
  }

  @Test("The monthly plan's own price and trial are quoted, not the yearly plan's")
  func monthlyPlan() {
    #expect(FirstRunServerOffer.resolve(hasAccess: false, plans: [yearly, monthly])
      == .subscription(monthlyPrice: "$0.99", trial: "1 week"))
  }

  @Test("A used-up trial leaves only the price")
  func noTrial() {
    var plan = monthly
    plan.trialDuration = nil
    #expect(FirstRunServerOffer.resolve(hasAccess: false, plans: [plan])
      == .subscription(monthlyPrice: "$0.99", trial: nil))
  }

  @Test("No price is quoted until a monthly plan has loaded")
  func unknown() {
    #expect(FirstRunServerOffer.resolve(hasAccess: false, plans: []) == .unknown)
    #expect(FirstRunServerOffer.resolve(hasAccess: false, plans: [yearly]) == .unknown)
  }
}
