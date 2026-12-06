import Testing
@testable import Sure

@Suite("Subscription copy")
struct SubscriptionCopyTests {
  @Test("A monthly plan gives its price by the month")
  func monthly() {
    let plan = SubscriptionPlan(id: "m", price: "$0.99", isAnnual: false)
    #expect(SubscriptionCopy.terms(for: plan) == "$0.99 a month. Cancel any time.")
    #expect(SubscriptionCopy.detail(for: plan) == "Billed monthly")
  }

  @Test("A trial comes before the price")
  func trial() {
    let plan = SubscriptionPlan(id: "y", price: "$9.99", isAnnual: true, trialDuration: "7 days")
    #expect(SubscriptionCopy.terms(for: plan) == "7 days free, then $9.99 a year. Cancel any time.")
  }

  @Test("A yearly plan shows what it comes to each month")
  func yearly() {
    let plan = SubscriptionPlan(id: "y", price: "$9.99", isAnnual: true, monthlyEquivalent: "$0.83")
    #expect(SubscriptionCopy.detail(for: plan) == "$0.83 a month, billed yearly")
    #expect(SubscriptionCopy.detail(for: SubscriptionPlan(id: "y", price: "$9.99", isAnnual: true)) == "Billed yearly")
  }
}
