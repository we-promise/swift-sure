import Foundation

enum AccountValueAmountParser {
  /// Reads an account value typed by a person. Unlike a transaction's
  /// amount it may be zero (an empty account) or below zero (an overdraft).
  static func parse(_ text: String, locale: Locale = .current) -> Decimal? {
    var trimmed = text.trimmingCharacters(in: .whitespaces)
    var isNegative = false
    if let first = trimmed.first, first == "-" || first == "−" {
      isNegative = true
      trimmed.removeFirst()
    }
    if let value = AmountParser.parse(trimmed, locale: locale) {
      return isNegative ? -value : value
    }
    // `AmountParser` only takes amounts above zero; "0", "0.00" and "0,0" are zero.
    let separators = trimmed.count { $0 == "." || $0 == "," }
    guard trimmed.contains("0"), separators <= 1,
          trimmed.allSatisfy({ $0 == "0" || $0 == "." || $0 == "," }) else { return nil }
    return 0
  }
}
