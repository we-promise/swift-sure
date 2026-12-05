import Testing
@testable import Sure

@Suite("Plan setup")
struct PlanSetupTests {
  @Test("A trial leads the price line")
  func trial() {
    let line = PlanSetupView.priceLine(for: .subscription(monthlyPrice: "$0.99", trial: "7 days"))
    #expect(line == "7 days free, then $0.99 a month. Apple Wallet stays free.")
  }

  @Test("Without a trial the line gives the monthly price")
  func price() {
    let line = PlanSetupView.priceLine(for: .subscription(monthlyPrice: "$0.99", trial: nil))
    #expect(line == "$0.99 a month. Apple Wallet stays free.")
  }

  @Test("A subscriber is told the server is covered")
  func included() {
    #expect(PlanSetupView.priceLine(for: .included) == "Your subscription covers it.")
  }

  @Test("No price is invented when the App Store has not answered")
  func unknown() {
    #expect(PlanSetupView.priceLine(for: .unknown) == "Needs a subscription. Apple Wallet stays free.")
  }
}
