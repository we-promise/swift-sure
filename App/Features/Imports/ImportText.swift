import Foundation

/// The words for an import's kind and state, kept apart from the views so
/// they can be tested.
enum ImportText {
  /// Sure's type name in plain words. A kind this app does not know keeps
  /// Sure's own name.
  static func kind(_ typeName: String) -> String {
    switch typeName {
    case "TransactionImport": String(localized: "Transactions")
    case "TradeImport": String(localized: "Trades")
    case "AccountImport": String(localized: "Accounts")
    case "MintImport": String(localized: "Mint")
    case "ActualImport": String(localized: "Actual Budget")
    case "YnabImport": String(localized: "YNAB")
    case "CategoryImport": String(localized: "Categories")
    case "RuleImport": String(localized: "Rules")
    case "MerchantImport": String(localized: "Merchants")
    case "PdfImport": String(localized: "PDF statement")
    case "QifImport": String(localized: "QIF file")
    case "SureImport": String(localized: "Sure export")
    default: typeName
    }
  }

  static func status(_ record: ImportRecord) -> String {
    switch record.status {
    case .pending:
      record.isUploaded
        ? String(localized: "Uploaded, not imported yet")
        : String(localized: "Waiting for a file")
    case .importing: String(localized: "Importing now")
    case .complete: String(localized: "Imported")
    case .failed: String(localized: "Failed")
    case .reverting: String(localized: "Being undone")
    case .revertFailed: String(localized: "Couldn’t be undone")
    }
  }

  static func rows(_ count: Int) -> String {
    count == 1 ? String(localized: "1 row") : String(localized: "\(count) rows")
  }

  /// What Sure said about a file, as short lines: the count first, then
  /// anything that stands in the way.
  static func checkLines(_ check: ImportCheck, kind: ImportKind) -> [String] {
    var lines: [String] = []
    switch kind {
    case .transactions:
      lines.append(String(localized: "Sure read \(rows(check.rowsCount))."))
    case .sure:
      lines.append(String(localized: "Sure read \(check.rowsCount) records."))
      if let invalid = check.invalidRowsCount, invalid > 0 {
        lines.append(String(localized: "\(invalid) of them can’t be used."))
      }
    }
    if !check.missingRequiredHeaders.isEmpty {
      let names = check.missingRequiredHeaders.joined(separator: ", ")
      lines.append(String(localized: "Missing columns: \(names)."))
    }
    return lines
  }

  /// An example of a date in a `strftime` pattern, for the picker.
  static func dateExample(_ pattern: String) -> String {
    pattern
      .replacingOccurrences(of: "%Y", with: "2026")
      .replacingOccurrences(of: "%y", with: "26")
      .replacingOccurrences(of: "%m", with: "12")
      .replacingOccurrences(of: "%d", with: "31")
      .replacingOccurrences(of: "%b", with: "Dec")
      .replacingOccurrences(of: "%B", with: "December")
  }

  /// Sure's counts for a finished Sure export, one line per kind of record,
  /// in Sure's own words.
  static func summaryLines(_ summary: [String: [String: Int]]) -> [String] {
    summary.keys.sorted().compactMap { entity in
      guard let counts = summary[entity], !counts.isEmpty else { return nil }
      let parts = counts.keys.sorted().map { "\(counts[$0] ?? 0) \(words($0))" }
      return "\(words(entity).capitalized): \(parts.joined(separator: ", "))"
    }
  }

  private static func words(_ key: String) -> String {
    key.replacingOccurrences(of: "_", with: " ")
  }
}
