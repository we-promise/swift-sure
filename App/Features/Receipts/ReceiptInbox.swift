import Foundation

struct ReceiptInbox: Hashable {
  enum Filter: CaseIterable {
    case all, review, unmatched, filed

    var title: String {
      switch self {
      case .all: String(localized: "All")
      case .review: String(localized: "Review")
      case .unmatched: String(localized: "Unmatched")
      case .filed: String(localized: "Filed")
      }
    }
  }

  enum Order: CaseIterable {
    case newest, oldest, highest, lowest, merchant

    var title: String {
      switch self {
      case .newest: String(localized: "Newest first")
      case .oldest: String(localized: "Oldest first")
      case .highest: String(localized: "Highest amount")
      case .lowest: String(localized: "Lowest amount")
      case .merchant: String(localized: "Merchant A to Z")
      }
    }
  }

  struct Row: Identifiable {
    let receipt: Receipt
    let status: Filter
    let transaction: FinanceTransaction?
    let printed: ReceiptPrint?
    let matchCount: Int
    let failed: Bool
    let checking: Bool
    var id: Receipt.ID { receipt.id }
    var merchant: String? { transaction?.merchant ?? printed?.merchant }
    var amount: Decimal? { transaction?.amount.decimalValue ?? printed?.amount }
    var total: String? { transaction.map { FinanceFormatters.currency($0.amount) } ?? printed?.total }

    @MainActor
    init(_ receipt: Receipt, review: ReceiptReview) {
      self.receipt = receipt
      printed = review.printed[receipt.id] ?? receipt.printed
      let suggestions = review.matches[receipt.id]
      matchCount = suggestions?.count ?? 0
      failed = review.failures.contains(receipt.id)
      checking = receipt.filing == .inbox && suggestions == nil && !failed
      switch receipt.filing {
      case .inbox:
        status = suggestions?.isEmpty == false ? .review : .unmatched
        transaction = matchCount == 1 ? suggestions?.first : nil
      case .linked(let key):
        status = .filed
        transaction = review.linked[key]
      case .filed:
        status = .filed
        transaction = nil
      }
    }

    var title: String {
      if let merchant { return merchant }
      if matchCount > 1 { return String(localized: "Multiple possible charges") }
      return receipt.isPDF ? String(localized: "PDF receipt") : String(localized: "Photo receipt")
    }

    func daysSinceCapture(on date: Date, calendar: Calendar) -> Int {
      let start = calendar.startOfDay(for: receipt.savedAt)
      let end = calendar.startOfDay(for: date)
      return max(0, calendar.dateComponents([.day], from: start, to: end).day ?? 0)
    }

    func contains(_ term: String) -> Bool {
      if term.isEmpty || title.localizedStandardContains(term) { return true }
      let date = receipt.savedAt.formatted(date: .long, time: .omitted)
      let short = receipt.savedAt.formatted(date: .abbreviated, time: .omitted)
      return short.localizedStandardContains(term) || date.localizedStandardContains(term)
        || total?.localizedStandardContains(term) == true
        || printed?.merchant?.localizedStandardContains(term) == true
        || printed?.total?.localizedStandardContains(term) == true
    }
  }

  var filter: Filter = .all
  var search = ""
  var period: DateInterval?
  private var orders: [Filter: Order] = [:]

  init(filter: Filter = .all) { self.filter = filter }

  var order: Order {
    get { orders[filter] ?? (filter == .review || filter == .unmatched ? .oldest : .newest) }
    set { orders[filter] = newValue }
  }

  func results(_ rows: [Row]) -> (items: [Row], reviewCount: Int) {
    let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
    var count = 0
    var items = rows.filter { row in
      if let period, !(period.start..<period.end).contains(row.receipt.savedAt) { return false }
      guard filter == .all || filter == row.status || row.status == .review,
            row.contains(term) else { return false }
      if row.status == .review { count += 1 }
      return filter == .all || filter == row.status
    }
    // The store supplies newest first. Keep this order for ties and missing fields.
    switch order {
    case .newest: break
    case .oldest: items.reverse()
    case .highest, .lowest:
      let descending = order == .highest
      let values = items.map { ($0, $0.amount) }
      items = values.sorted { lhs, rhs in
        guard let left = lhs.1, let right = rhs.1 else { return lhs.1 != nil }
        return descending ? left > right : left < right
      }.map(\.0)
    case .merchant:
      items.sort {
        guard let left = $0.merchant, let right = $1.merchant else { return $0.merchant != nil }
        return left.localizedStandardCompare(right) == .orderedAscending
      }
    }
    return (items, count)
  }
}
