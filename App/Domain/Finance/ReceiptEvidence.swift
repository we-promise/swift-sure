import Foundation

/// Text can suggest an expense, never set an amount or choose a link.
/// Keep ties for review. A numeric substring alone is not a match.
struct ReceiptEvidence: Sendable {
  enum Source: Sendable { case vision, visionAndModel }

  let text: String
  var merchant: String?
  var total: String?
  var source: Source?

  func suggestions(in expenses: [FinanceTransaction]) async -> [FinanceTransaction] {
    expenses.filter(suggests)
  }

  func suggests(_ transaction: FinanceTransaction) -> Bool {
    guard transaction.detail.source == .sure, transaction.kind == .expense,
          !transaction.detail.isPending, transaction.amount.minorUnits > 0 else { return false }
    let names = [transaction.merchant, transaction.detail.merchantName ?? ""]
    let merchantText = verified(merchant) ?? text
    guard names.contains(where: { name in
      name.count >= 3 && merchantText.localizedStandardContains(name)
    }) else { return false }

    let money = transaction.amount
    let codes = text.split(whereSeparator: { !$0.isLetter }).compactMap { word -> CurrencyCode? in
      guard word.count == 3, word == word.uppercased() else { return nil }
      return CurrencyCode(String(word))
    }
    guard codes.isEmpty || codes.allSatisfy({ $0 == money.currency }) else { return false }
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.numberStyle = .decimal
    formatter.usesGroupingSeparator = false
    formatter.minimumFractionDigits = money.currency.minorUnitDigits
    formatter.maximumFractionDigits = money.currency.minorUnitDigits
    guard let expected = formatter.string(from: money.decimalValue as NSDecimalNumber) else { return false }
    let comma = expected.replacingOccurrences(of: ".", with: ",")
    func containsAmount(_ source: String) -> Bool {
      let tokens = source.split { !$0.isNumber && $0 != "." && $0 != "," }
      return tokens.contains { $0 == expected || $0 == comma }
    }
    return containsAmount(text) && (verified(total).map(containsAmount) ?? true)
  }

  private func verified(_ value: String?) -> String? {
    guard let value, !value.isEmpty, text.contains(value) else { return nil }
    return value
  }
}
