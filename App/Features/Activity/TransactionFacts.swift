import Foundation

/// The label and value rows of a transaction's detail screen. Rows with
/// nothing to say are left out.
struct TransactionFacts: Equatable {
  struct Fact: Equatable, Identifiable {
    var label: String
    var value: String
    var isCategory = false
    var isMerchant = false
    var isTags = false
    var id: String { label }
  }

  var facts: [Fact]

  /// - Parameter accountName: the account's name when the transaction does
  ///   not carry one, as with Apple Wallet.
  /// - Parameter isEditable: the merchant and tags can be set, so their rows
  ///   are there even with nothing in them.
  init(transaction: FinanceTransaction, accountName: String?, isEditable: Bool = false) {
    let detail = transaction.detail
    var facts = [Fact(label: String(localized: "Date"), value: FinanceFormatters.longDate(transaction.date))]
    if detail.isPending {
      facts.append(Fact(label: String(localized: "Status"), value: String(localized: "Pending")))
    }
    if let account = detail.accountName ?? accountName {
      facts.append(Fact(label: String(localized: "Account"), value: account))
    }
    facts.append(Fact(label: String(localized: "Category"), value: transaction.category, isCategory: true))
    if isEditable {
      // The merchant's name is dropped when it only repeats the title.
      let merchant = detail.merchantName ?? (detail.merchantID == nil ? String(localized: "None") : transaction.merchant)
      facts.append(Fact(label: String(localized: "Merchant"), value: merchant, isMerchant: true))
    } else if let merchant = detail.merchantName {
      facts.append(Fact(label: String(localized: "Merchant"), value: merchant))
    }
    if let statement = detail.statementDescription {
      facts.append(Fact(label: String(localized: "On your statement"), value: statement))
    }
    if !detail.tags.isEmpty {
      facts.append(Fact(label: String(localized: "Tags"), value: detail.tags.joined(separator: ", "), isTags: true))
    } else if isEditable {
      facts.append(Fact(label: String(localized: "Tags"), value: String(localized: "None"), isTags: true))
    }
    switch detail.source {
    case .sure: facts.append(Fact(label: String(localized: "From"), value: String(localized: "Sure")))
    case .wallet: facts.append(Fact(label: String(localized: "From"), value: String(localized: "Apple Wallet")))
    case nil: break
    }
    self.facts = facts
  }

  /// Other transactions with the same title, newest first.
  static func others(
    like transaction: FinanceTransaction, in transactions: [FinanceTransaction], limit: Int = 5
  ) -> [FinanceTransaction] {
    let title = transaction.merchant.lowercased()
    return Array(
      transactions
        .filter { $0.id != transaction.id && $0.merchant.lowercased() == title }
        .sorted { $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date > $1.date }
        .prefix(limit)
    )
  }
}
