import Foundation

struct ReceiptChargeList: Hashable {
  enum Scope: String, Identifiable {
    case suggested, all
    var id: Self { self }
  }

  var scope: Scope
  var search = ""
  var accountID: UUID?

  /// Saving a receipt is only a hint about timing. Keep all candidates and
  /// preserve their original order for charges equally far from that day.
  static func nearest(_ charges: [FinanceTransaction], to savedAt: Date, calendar: Calendar) -> [FinanceTransaction] {
    guard charges.count > 1 else { return charges }
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.timeZone = calendar.timeZone
    let savedDay = gregorian.startOfDay(for: savedAt)
    func distance(_ day: LocalDate) -> Int {
      let components = DateComponents(year: day.year, month: day.month, day: day.day)
      guard let date = gregorian.date(from: components),
            let days = gregorian.dateComponents([.day], from: savedDay, to: date).day else { return .max }
      return abs(days)
    }
    return charges.map { ($0, distance($0.date)) }.sorted { $0.1 < $1.1 }.map(\.0)
  }

  struct Day: Identifiable {
    let id: LocalDate
    var charges: [FinanceTransaction]
  }

  /// Keep the order of the first charge on each day, including proximity order.
  static func days(_ charges: [FinanceTransaction]) -> [Day] {
    var index: [LocalDate: Int] = [:]
    var groups: [Day] = []
    for charge in charges {
      if let position = index[charge.date] {
        groups[position].charges.append(charge)
      } else {
        index[charge.date] = groups.count
        groups.append(Day(id: charge.date, charges: [charge]))
      }
    }
    return groups
  }

  var isFiltered: Bool { accountID != nil || !search.isEmpty }

  /// Formatting dates and amounts for a long history should not block typing.
  @concurrent
  func results(_ charges: [FinanceTransaction], accountNames: [UUID: String]) async throws -> [FinanceTransaction] {
    let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
    guard accountID != nil || !term.isEmpty else { return charges }
    return try charges.filter { charge in
      try Task.checkCancellation()
      if let accountID, charge.accountID != accountID { return false }
      if term.isEmpty { return true }
      let account = charge.detail.accountName ?? accountNames[charge.accountID]
      return charge.merchant.localizedStandardContains(term)
        || account?.localizedStandardContains(term) == true
        || charge.detail.statementDescription?.localizedStandardContains(term) == true
        || charge.date.iso8601String.contains(term)
        || FinanceFormatters.fullDate(charge.date).localizedStandardContains(term)
        || FinanceFormatters.longDate(charge.date).localizedStandardContains(term)
        || charge.displayAmount.localizedStandardContains(term)
    }
  }
}
