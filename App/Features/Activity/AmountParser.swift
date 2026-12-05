import Foundation

enum AmountParser {
  /// Reads an amount typed by a person, accepting either "12.50" or "12,50".
  /// Returns nil unless it is a number above zero.
  static func parse(_ text: String, locale: Locale = .current) -> Decimal? {
    let trimmed = text.trimmingCharacters(in: .whitespaces)
    guard !trimmed.isEmpty else { return nil }
    let allowed = CharacterSet(charactersIn: "0123456789.,")
    guard trimmed.unicodeScalars.allSatisfy(allowed.contains) else { return nil }
    let separatorCount = trimmed.count { $0 == "." || $0 == "," }
    let value: Decimal?
    if separatorCount <= 1 {
      // The decimal keypad offers one separator, so a lone one is the decimal point.
      value = Decimal(string: trimmed.replacingOccurrences(of: ",", with: "."), locale: Locale(identifier: "en_US_POSIX"))
    } else {
      // Grouped input such as "1,234.56" is read by the person's own locale.
      value = try? Decimal(trimmed, format: .number.locale(locale))
    }
    guard let value, value > 0 else { return nil }
    return value
  }
}
