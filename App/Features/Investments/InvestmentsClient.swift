import Foundation

/// What a Sure server offers for investments: holdings, trades, securities
/// and their prices.
protocol InvestmentsClient {
  /// Holdings dated on or after `start`, in one account or in all of them.
  func fetchHoldings(accountID: UUID?, from start: LocalDate) async throws -> [Holding]
  /// Trades dated on or after `start`, in one account or in all of them.
  func fetchTrades(accountID: UUID?, from start: LocalDate) async throws -> [Trade]
  func createTrade(_ draft: TradeDraft) async throws
  func updateTrade(id: UUID, _ change: TradeChange) async throws -> Trade
  func deleteTrade(id: UUID) async throws
  /// Every security the family's investment data refers to.
  func fetchSecurities() async throws -> [InvestmentSecurity]
  func fetchSecurity(id: UUID) async throws -> InvestmentSecurity
  /// One security's prices dated on or after `start`.
  func fetchSecurityPrices(securityID: UUID, from start: LocalDate) async throws -> [SecurityPrice]
}
