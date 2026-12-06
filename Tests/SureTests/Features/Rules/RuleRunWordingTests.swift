import Foundation
import Testing
@testable import Sure

@Suite("Rule run wording")
struct RuleRunWordingTests {
  private func run(
    _ outcome: TransactionRuleRun.Outcome, trigger: TransactionRuleRun.Trigger = .scheduled,
    queued: Int = 40, processed: Int = 40, modified: Int = 3, error: String? = nil
  ) -> TransactionRuleRun {
    TransactionRuleRun(
      id: UUID(), ruleID: UUID(), ruleName: "Rides", trigger: trigger, outcome: outcome,
      transactionsQueued: queued, transactionsProcessed: processed, transactionsModified: modified,
      executedAt: Date(timeIntervalSince1970: 1_786_788_000), errorMessage: error
    )
  }

  @Test("Each outcome reads as one plain line")
  func summary() {
    #expect(RuleRunWording.summary(run(.success)) == "Changed 3 of 40 transactions")
    #expect(RuleRunWording.summary(run(.success, modified: 0)) == "Checked 40 transactions, changed none")
    #expect(RuleRunWording.summary(run(.success, processed: 1, modified: 0)) == "Checked 1 transaction, changed none")
    #expect(RuleRunWording.summary(run(.success, queued: 0, processed: 0, modified: 0)) == "No transactions to check")
    #expect(RuleRunWording.summary(run(.pending, processed: 12)) == "Still running · 12 of 40 checked")
    #expect(RuleRunWording.summary(run(.failed, error: "Category is gone")) == "Failed: Category is gone")
    #expect(RuleRunWording.summary(run(.failed)) == "Failed")
    #expect(RuleRunWording.summary(run(.other("paused_for_review"))) == "paused for review")
  }

  @Test("The occasion says when and what set it off")
  func occasion() {
    let utc = TimeZone(secondsFromGMT: 0)!
    let locale = Locale(identifier: "en_US")
    var style = Date.FormatStyle(date: .abbreviated, time: .shortened)
    style.timeZone = utc
    style.locale = locale
    let when = Date(timeIntervalSince1970: 1_786_788_000).formatted(style)

    #expect(RuleRunWording.occasion(run(.success, trigger: .manual), timeZone: utc, locale: locale) == "\(when) · Run by hand")
    #expect(RuleRunWording.occasion(run(.success), timeZone: utc, locale: locale) == "\(when) · Run on schedule")
    #expect(RuleRunWording.trigger(.other("on_import")) == "on import")
  }
}
