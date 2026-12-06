import Foundation

/// Reads a decimal written the way a server writes one: digits, an optional
/// point and exponent, no grouping and no currency symbol.
enum PlainDecimal {
  static func parse(_ text: String) -> Decimal? {
    guard text.range(
      of: #"^-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?$"#,
      options: .regularExpression
    ) != nil else { return nil }
    return Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))
  }
}
