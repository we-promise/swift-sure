import Foundation

public struct FinanceKitHistoryCheckpoint: Codable, Equatable, Sendable {
  public var accountToken: Data?
  public var balanceTokens: [UUID: Data]
  public var transactionTokens: [UUID: Data]

  public static var empty: FinanceKitHistoryCheckpoint {
    FinanceKitHistoryCheckpoint(accountToken: nil, balanceTokens: [:], transactionTokens: [:])
  }

  public init(accountToken: Data? = nil, balanceTokens: [UUID: Data], transactionTokens: [UUID: Data]) {
    self.accountToken = accountToken
    self.balanceTokens = balanceTokens
    self.transactionTokens = transactionTokens
  }
}
