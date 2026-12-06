import Foundation

public struct FinanceKitSourceMoney: Codable, Equatable, Sendable {
  public enum Direction: String, Codable, Sendable {
    case credit
    case debit
  }

  public var amount: String
  public var currency: String
  public var direction: Direction

  public init(amount: String, currency: String, direction: Direction) {
    self.amount = amount
    self.currency = currency
    self.direction = direction
  }
}
