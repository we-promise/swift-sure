import Testing
@testable import Sure

@Suite("Subscription copy")
struct SubscriptionCopyTests {
  @Test("A monthly plan gives its price by the month")
  func monthly() {
    let plan = SubscriptionPlan(id: "m", price: "$0.99", isAnnual: false)
    #expect(SubscriptionCopy.terms(for: plan) == "$0.99 a month. Cancel anytime.")
  }

  @Test("The button states the trial and the terms give the renewal price")
  func trial() {
    let plan = SubscriptionPlan(id: "y", price: "$9.99", isAnnual: true, trialDuration: "7 days")
    #expect(SubscriptionCopy.terms(for: plan) == "Then $9.99 a year. Cancel anytime.")
  }

  @Test("A yearly plan shows the full price without a monthly equivalent")
  func yearly() {
    let plan = SubscriptionPlan(id: "y", price: "$9.99", isAnnual: true, monthlyEquivalent: "$0.83")
    #expect(SubscriptionCopy.terms(for: plan) == "$9.99 a year. Cancel anytime.")
  }
}
