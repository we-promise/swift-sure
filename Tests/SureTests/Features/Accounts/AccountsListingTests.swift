import Foundation
import Testing
@testable import Sure

@Suite("Accounts screen listing")
struct AccountsListingTests {
  private let usd = CurrencyCode("USD")!
  private let eur = CurrencyCode("EUR")!

  @Test("Wallet accounts come first, then Sure accounts by kind with debts last")
  func order() {
    let listing = AccountsListing(
      local: [wallet("Apple Card", .liability, 12_000)],
      sure: [sure("Visa", .credit, 50_000), sure("House", .property, 1), sure("Brokerage", .investment, 1),
        sure("Checking", .cash, 1)]
    )
    #expect(listing.sections.map(\.kind) == [
      .onDevice, .sure(.cash), .sure(.investment), .sure(.property), .sure(.credit)
    ])
    #expect(listing.sections.first?.rows.map(\.source) == [.wallet])
  }

  @Test("A Sure account carries the bank connection matched to it, and only that one")
  func connections() throws {
    let checking = sure("Checking", .cash, 1)
    let savings = sure("Savings", .cash, 1)
    let bank = BankConnection(id: UUID(), name: "Bank", linkedAccountCount: 1, lastSyncedAt: nil, health: .ok)
    let listing = AccountsListing(local: [], sure: [checking, savings], connections: [checking.id: bank])
    let rows = try #require(listing.sections.first?.rows)
    #expect(rows.map(\.connection) == [bank, nil])
  }

  @Test("Kinds with no accounts are left out, and nothing at all gives no sections")
  func emptyKinds() {
    #expect(AccountsListing(local: [], sure: []).sections.isEmpty)
    #expect(AccountsListing(local: [], sure: [sure("Checking", .cash, 1)]).sections.map(\.kind) == [.sure(.cash)])
  }

  @Test("A group of several accounts in one currency shows their sum; a single account shows none")
  func totals() throws {
    let listing = AccountsListing(
      local: [],
      sure: [sure("Checking", .cash, 150_050), sure("Savings", .cash, 49_950), sure("House", .property, 1)]
    )
    let cash = try #require(listing.sections.first { $0.kind == .sure(.cash) })
    #expect(cash.total == DecimalMoney(amount: 2_000, currency: usd))
    let property = try #require(listing.sections.first { $0.kind == .sure(.property) })
    #expect(property.total == nil)
  }

  @Test("Debt keeps its sign in rows and totals")
  func debtSign() throws {
    let listing = AccountsListing(local: [], sure: [sure("Visa", .credit, 50_000), sure("Amex", .credit, 25_000)])
    let credit = try #require(listing.sections.first)
    #expect(credit.rows.map(\.balance?.amount) == [-500, -250])
    #expect(credit.total == DecimalMoney(amount: -750, currency: usd))
  }

  @Test("Balances that cannot be added show no total")
  func noTotal() throws {
    let mixedCurrency = AccountsListing(local: [], sure: [
      sure("Checking", .cash, 100), sure("Euro", .cash, 100, currency: eur)
    ])
    #expect(try #require(mixedCurrency.sections.first).total == nil)

    let missing = AccountsListing(local: [wallet("Apple Cash", .asset, 100), wallet("Savings", .asset, nil)], sure: [])
    #expect(try #require(missing.sections.first).total == nil)
    #expect(try #require(missing.sections.first).rows.last?.balance == nil)

    let ownedAndOwed = AccountsListing(
      local: [wallet("Apple Cash", .asset, 100), wallet("Apple Card", .liability, 100)], sure: []
    )
    #expect(try #require(ownedAndOwed.sections.first).total == nil)

    let owned = AccountsListing(local: [wallet("Apple Cash", .asset, 100), wallet("Savings", .asset, 250)], sure: [])
    #expect(try #require(owned.sections.first).total == DecimalMoney(amount: Decimal(string: "3.5")!, currency: usd))
  }

  private func wallet(_ name: String, _ kind: LocalFinancialAccount.Kind, _ minorUnits: Int64?) -> LocalFinancialAccount {
    LocalFinancialAccount(
      id: UUID(), name: name, institutionName: "Apple", kind: kind,
      balance: minorUnits.map { Money(minorUnits: $0, currency: usd) }
    )
  }

  private func sure(
    _ name: String, _ kind: AccountKind, _ minorUnits: Int64, currency: CurrencyCode? = nil
  ) -> FinanceAccount {
    FinanceAccount(
      id: UUID(), name: name, institution: "Bank", kind: kind,
      balance: Money(minorUnits: minorUnits, currency: currency ?? usd), tintName: "blue"
    )
  }
}
