import Foundation

/// Searchable fragments of the paper receipt. Never use them to create or
/// change a transaction. Unclear totals stay blank.
struct ReceiptPrint: Codable, Equatable, Sendable {
  let merchant: String?
  let total: String?

  init(evidence: ReceiptEvidence) {
    let lines = evidence.text.split(whereSeparator: \.isNewline).map {
      $0.trimmingCharacters(in: .whitespaces)
    }
    let name = evidence.merchant.flatMap { lines.contains($0) ? $0 : nil } ?? lines.first
    if let name, (2...70).contains(name.count), name.contains(where: \.isLetter),
       !name.contains(where: \.isNumber), !name.contains("@"), !name.contains("://"),
       name.lowercased() != "total" {
      merchant = name
    } else {
      merchant = nil
    }
    // Require a printed total line even when a model picked a number.
    let totals = lines.enumerated().compactMap { index, line -> String? in
      let lower = line.lowercased()
      guard let label = ["total", "grand total", "amount paid"].first(where: { lower.hasPrefix($0) }) else { return nil }
      let rest = line.dropFirst(label.count)
      guard rest.first.map({ $0.isWhitespace || $0 == ":" }) ?? true else { return nil }
      let inline = rest.drop(while: { $0.isWhitespace || $0 == ":" })
      let value = inline.isEmpty ? lines.dropFirst(index + 1).first : String(inline)
      guard let value, Self.amount(value) != nil else { return nil }
      return value
    }
    total = Set(totals).count == 1 ? totals.first : nil
  }

  var amount: Decimal? { total.flatMap(Self.amount) }

  private static func amount(_ value: String) -> Decimal? {
    let digits = value.trimmingCharacters(in: CharacterSet(charactersIn: "$€£¥₹ ").union(.whitespaces))
    let parts = digits.split(omittingEmptySubsequences: false) { $0 == "." || $0 == "," }
    guard let whole = parts.first, (1...12).contains(whole.count),
          parts.allSatisfy({ $0.allSatisfy(\.isNumber) }),
          parts.count == 1 || (parts.count == 2 && parts[1].count == 2) else { return nil }
    return Decimal(string: parts.joined(separator: "."), locale: Locale(identifier: "en_US_POSIX"))
  }
}
