import Foundation
@testable import Sure

enum InvestmentFixture {
  static let usd = CurrencyCode("USD")!
  static let brokerage = id(101)
  static let pension = id(102)
  static let acme = id(601)
  static var calendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar
  }
  /// 15 August 2026, midday UTC.
  static let now = Date(timeIntervalSince1970: 1_786_795_200)

  static func id(_ number: Int) -> UUID {
    UUID(uuidString: "00000000-0000-4000-8000-\(String(format: "%012d", number))")!
  }

  static func day(_ day: Int, month: Int = 8) -> LocalDate {
    try! LocalDate(year: 2026, month: month, day: day)
  }

  static func holding(
    _ number: Int, _ ticker: String = "ACME", account: UUID = brokerage, accountName: String = "Brokerage", day: Int = 14
  ) -> Holding {
    Holding(
      id: id(800 + number), date: Self.day(day), quantity: 10, price: "$190.12", amount: "$1,901.20",
      currency: usd, averageCost: nil, accountID: account, accountName: accountName,
      securityID: acme, ticker: ticker, securityName: nil
    )
  }

  static func trade(_ number: Int, quantity: Decimal = 4, day: Int = 10, account: UUID = brokerage) -> Trade {
    Trade(
      id: id(700 + number), date: Self.day(day), name: "Buy ACME", amount: "$760.48", currency: usd,
      quantity: quantity, price: "$190.12", notes: nil, activityLabel: nil,
      accountID: account, accountName: "Brokerage",
      security: Trade.SecurityReference(id: acme, ticker: "ACME", name: "Acme Corp"), categoryName: nil
    )
  }

  static func security() -> InvestmentSecurity {
    InvestmentSecurity(id: acme, ticker: "ACME", name: "Acme Corp", kind: .standard, isOffline: false)
  }

  static func price(_ number: Int, day: Int, _ currency: String = "USD") -> SecurityPrice {
    SecurityPrice(
      id: id(900 + number), date: Self.day(day), price: "190.12", amount: 190,
      currency: CurrencyCode(currency)!, isProvisional: false
    )
  }

  static func account(_ id: UUID, _ name: String, kind: AccountKind = .investment) -> FinanceAccount {
    FinanceAccount(
      id: id, name: name, institution: "Bank", kind: kind,
      balance: Money(minorUnits: 100_000, currency: usd), tintName: "blue"
    )
  }
}

@MainActor
final class InvestmentsClientFake: InvestmentsClient {
  struct Read: Equatable {
    var accountID: UUID?
    var start: String
  }

  var holdings: [Holding] = []
  var trades: [Trade] = []
  var securities: [InvestmentSecurity] = []
  var prices: [SecurityPrice] = []
  var loadFailure: (any Error)?
  var changeFailure: (any Error)?
  var securityFailure: (any Error)?
  var priceFailure: (any Error)?

  private(set) var holdingReads: [Read] = []
  private(set) var tradeReads: [Read] = []
  private(set) var priceReads: [Read] = []
  private(set) var created: [TradeDraft] = []
  private(set) var changes: [TradeChange] = []
  private(set) var deleted: [UUID] = []

  func fetchHoldings(accountID: UUID?, from start: LocalDate) async throws -> [Holding] {
    holdingReads.append(Read(accountID: accountID, start: start.iso8601String))
    if let loadFailure { throw loadFailure }
    return holdings.filter { accountID == nil || $0.accountID == accountID }
  }

  func fetchTrades(accountID: UUID?, from start: LocalDate) async throws -> [Trade] {
    tradeReads.append(Read(accountID: accountID, start: start.iso8601String))
    if let loadFailure { throw loadFailure }
    return trades.filter { accountID == nil || $0.accountID == accountID }
  }

  func createTrade(_ draft: TradeDraft) async throws {
    if let changeFailure { throw changeFailure }
    created.append(draft)
    trades.insert(InvestmentFixture.trade(50 + created.count, quantity: draft.quantity, account: draft.accountID), at: 0)
  }

  func updateTrade(id: UUID, _ change: TradeChange) async throws -> Trade {
    if let changeFailure { throw changeFailure }
    changes.append(change)
    guard let index = trades.firstIndex(where: { $0.id == id }) else { throw SureAPIError.notFound }
    trades[index].date = change.date
    trades[index].notes = change.notes.isEmpty ? nil : change.notes
    if let terms = change.terms {
      trades[index].quantity = terms.side == .sell ? -terms.quantity : terms.quantity
    }
    return trades[index]
  }

  func deleteTrade(id: UUID) async throws {
    if let changeFailure { throw changeFailure }
    deleted.append(id)
    trades.removeAll { $0.id == id }
  }

  func fetchSecurities() async throws -> [InvestmentSecurity] {
    if let securityFailure { throw securityFailure }
    return securities
  }

  func fetchSecurity(id: UUID) async throws -> InvestmentSecurity {
    if let securityFailure { throw securityFailure }
    guard let security = securities.first(where: { $0.id == id }) else { throw SureAPIError.notFound }
    return security
  }

  func fetchSecurityPrices(securityID: UUID, from start: LocalDate) async throws -> [SecurityPrice] {
    priceReads.append(Read(accountID: securityID, start: start.iso8601String))
    if let priceFailure { throw priceFailure }
    return prices
  }
}
