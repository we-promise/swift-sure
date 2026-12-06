import Foundation

/// The words for one run of a rule, kept apart from the view so they can be
/// tested.
enum RuleRunWording {
  /// What the run did: "Changed 3 of 40 transactions".
  static func summary(_ run: TransactionRuleRun) -> String {
    switch run.outcome {
    case .pending:
      return String(localized: "Still running · \(run.transactionsProcessed) of \(run.transactionsQueued) checked")
    case .success:
      if run.transactionsProcessed == 0 { return String(localized: "No transactions to check") }
      if run.transactionsModified == 0 {
        return run.transactionsProcessed == 1
          ? String(localized: "Checked 1 transaction, changed none")
          : String(localized: "Checked \(run.transactionsProcessed) transactions, changed none")
      }
      return String(localized: "Changed \(run.transactionsModified) of \(run.transactionsProcessed) transactions")
    case .failed:
      return run.errorMessage.map { String(localized: "Failed: \($0)") } ?? String(localized: "Failed")
    case .other(let status):
      return status.replacingOccurrences(of: "_", with: " ")
    }
  }

  /// When it ran and what set it off: "Aug 15, 2026 at 10:00 · Run by hand".
  static func occasion(_ run: TransactionRuleRun, timeZone: TimeZone = .autoupdatingCurrent, locale: Locale = .autoupdatingCurrent) -> String {
    var style = Date.FormatStyle(date: .abbreviated, time: .shortened)
    style.timeZone = timeZone
    style.locale = locale
    return "\(run.executedAt.formatted(style)) · \(trigger(run.trigger))"
  }

  static func trigger(_ trigger: TransactionRuleRun.Trigger) -> String {
    switch trigger {
    case .manual: String(localized: "Run by hand")
    case .scheduled: String(localized: "Run on schedule")
    case .other(let name): name.replacingOccurrences(of: "_", with: " ")
    }
  }
}
