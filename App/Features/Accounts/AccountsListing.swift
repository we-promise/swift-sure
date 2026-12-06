import Foundation

/// What the Accounts screen lists: Wallet accounts kept on this device first,
/// then Sure accounts by kind, what is owned before what is owed.
struct AccountsListing: Equatable {
  struct Row: Equatable, Identifiable {
    enum Source: Equatable {
      /// Read from Apple Wallet on this device.
      case wallet
      /// Loaded from the Sure server.
      case sure
    }

    var id: UUID
    var source: Source
    var name: String
    var institution: String
    /// Nil when Wallet has not reported one.
    var balance: DecimalMoney?
    /// The Sure bank connection that feeds this account, when it can be told
    /// for certain (`BankConnectionMatch`). Its sync time is the account's.
    var connection: BankConnection? = nil
  }

  struct Section: Equatable, Identifiable {
    enum Kind: Hashable {
      case onDevice
      case sure(AccountKind)
    }

    var kind: Kind
    var rows: [Row]
    /// Shown beside the title. Nil for a single account, which already shows
    /// its balance, and whenever the balances cannot be added: a missing
    /// balance, more than one currency, or what is owned mixed with what is owed.
    var total: DecimalMoney?

    var id: Kind { kind }
  }

  static let kindOrder: [AccountKind] = [.cash, .investment, .property, .credit]

  var sections: [Section]

  init(local: [LocalFinancialAccount], sure: [FinanceAccount], connections: [UUID: BankConnection] = [:]) {
    var sections: [Section] = []
    if !local.isEmpty {
      let rows = local.map { account in
        Row(
          id: account.id, source: .wallet, name: account.name, institution: account.institutionName,
          balance: account.balance.map { DecimalMoney(amount: $0.decimalValue, currency: $0.currency) }
        )
      }
      let sameKind = Set(local.map(\.kind)).count == 1
      sections.append(Section(kind: .onDevice, rows: rows, total: sameKind ? Self.total(of: rows) : nil))
    }
    for kind in Self.kindOrder {
      let rows = sure.filter { $0.kind == kind }.map { account in
        Row(
          id: account.id, source: .sure, name: account.name, institution: account.displayInstitution,
          balance: account.displayBalance, connection: connections[account.id]
        )
      }
      if !rows.isEmpty {
        sections.append(Section(kind: .sure(kind), rows: rows, total: Self.total(of: rows)))
      }
    }
    self.sections = sections
  }

  private static func total(of rows: [Row]) -> DecimalMoney? {
    let balances = rows.compactMap(\.balance)
    guard rows.count > 1, balances.count == rows.count, let currency = balances.first?.currency,
          balances.allSatisfy({ $0.currency == currency }) else { return nil }
    return DecimalMoney(amount: balances.reduce(0) { $0 + $1.amount }, currency: currency)
  }
}
