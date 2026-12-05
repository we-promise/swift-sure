import Foundation

public struct FinanceKitSourceTransactionTombstone: Codable, Equatable, Sendable {
  public var sourceID: UUID
  public var sourceAccountID: UUID
  public var lineageID: UUID
  public var mappingVersion: Int

  private enum CodingKeys: String, CodingKey {
    case sourceID = "source_id"
    case sourceAccountID = "source_account_id"
    case lineageID = "lineage_id"
    case mappingVersion = "mapping_version"
  }

  public init(sourceID: UUID, sourceAccountID: UUID, lineageID: UUID, mappingVersion: Int) {
    self.sourceID = sourceID
    self.sourceAccountID = sourceAccountID
    self.lineageID = lineageID
    self.mappingVersion = mappingVersion
  }
}
