import Foundation

public struct FinanceKitSourceBalance: Codable, Equatable, Sendable {
  public enum Kind: String, Codable, Sendable {
    case available
    case booked
  }

  public var sourceID: UUID
  public var sourceAccountID: UUID
  public var lineageID: UUID
  public var mappingVersion: Int
  public var kind: Kind
  public var observedAt: Date
  public var money: FinanceKitSourceMoney

  private enum CodingKeys: String, CodingKey {
    case sourceID = "source_id"
    case sourceAccountID = "source_account_id"
    case lineageID = "lineage_id"
    case mappingVersion = "mapping_version"
    case kind
    case observedAt = "observed_at"
    case money
  }

  public init(
    sourceID: UUID,
    sourceAccountID: UUID,
    lineageID: UUID,
    mappingVersion: Int,
    kind: Kind,
    observedAt: Date,
    money: FinanceKitSourceMoney
  ) {
    self.sourceID = sourceID
    self.sourceAccountID = sourceAccountID
    self.lineageID = lineageID
    self.mappingVersion = mappingVersion
    self.kind = kind
    self.observedAt = observedAt
    self.money = money
  }
}
