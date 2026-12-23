import Foundation

/// Resolve claims across the whole schedule before calling any bill paid.
/// An equally good claim from a different bill leaves the payment unassigned.
struct BillPaymentMatcher {
  struct Group: Hashable {
    let merchantID: UUID?
    let payee: String?
    let name: String
    let accountID: UUID?
    let day: Int
    let amount: Money
    let range: ClosedRange<Int64>
    let kind: Bill.Kind
    let isIncome: Bool

    init(_ bill: Bill) {
      merchantID = bill.merchantID
      payee = BillPaymentMatcher.payee(bill.merchantName ?? bill.name)
      name = bill.name
      accountID = bill.accountID
      day = bill.expectedDayOfMonth
      amount = bill.amount
      range = bill.amountRange
      kind = bill.kind
      isIncome = bill.isIncome
    }
  }

  private struct Claim {
    let group: Group
    let index: Int
    let rank: (identity: Int, account: Int, days: Int, difference: Int64)
    var tied = false
  }

  private var groups: [Group: [UUID]] = [:]
  private var best: [UUID: Claim] = [:]
  private let transactions: [FinanceTransaction]
  private let names: [String?]

  init(_ transactions: [FinanceTransaction]) {
    self.transactions = transactions
    names = transactions.map { Self.payee($0.detail.merchantName ?? $0.merchant) }
  }

  /// Identical obligations can be settled together only when there is a
  /// distinct payment for each. Register even those without a match.
  mutating func register(_ bill: Bill) -> Group? {
    let group = Group(bill)
    groups[group, default: []].append(bill.id)
    // All members have the same eligibility. Search their payments once.
    return groups[group]?.count == 1 ? group : nil
  }

  mutating func consider(_ index: Int, for group: Group, days: Int) {
    let payment = transactions[index]
    let exact: Bool
    if let expected = group.merchantID, let actual = payment.detail.merchantID {
      guard actual == expected else { return }
      exact = true
    } else {
      guard group.accountID != nil, let payee = group.payee, names[index] == payee else { return }
      exact = false
    }
    let amount = payment.amount.minorUnits
    guard amount > 0, group.amount.minorUnits > 0 else { return }
    let claim = Claim(group: group, index: index, rank: (
      exact ? 0 : 1, group.accountID == nil ? 1 : 0, abs(days), abs(amount - group.amount.minorUnits)
    ))
    if let previous = best[payment.id], previous.rank <= claim.rank {
      if previous.rank == claim.rank && previous.group != group { best[payment.id]?.tied = true }
      return
    }
    best[payment.id] = claim
  }

  func matches() -> [UUID: FinanceTransaction] {
    var result: [UUID: FinanceTransaction] = [:]
    let byGroup = Dictionary(grouping: best.values.filter { !$0.tied }, by: \.group)
    for (group, claims) in byGroup {
      guard let bills = groups[group], claims.count >= bills.count else { continue }
      let sorted = claims.sorted {
        if $0.rank != $1.rank { return $0.rank < $1.rank }
        return transactions[$0.index].id < transactions[$1.index].id
      }
      // Never choose between equally plausible payments by identifier.
      if sorted.count > bills.count && sorted[bills.count - 1].rank == sorted[bills.count].rank { continue }
      for (bill, claim) in zip(bills.sorted(), sorted) { result[bill] = transactions[claim.index] }
    }
    return result
  }

  private static func payee(_ text: String) -> String? {
    let name = text.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    guard name.contains(where: \.isLetter),
          !["payment", "purchase", "transaction", "bill", "unknown", "unnamed", "transfer"].contains(name),
          name != String(localized: "Unnamed").lowercased() else { return nil }
    return name
  }
}
