import Foundation

public struct FinanceKitAccountBinding: Codable, Equatable, Sendable {
  public var sourceAccountID: UUID
  public var lineageID: UUID
  public var mappingVersion: Int

  public init(sourceAccountID: UUID, lineageID: UUID, mappingVersion: Int) throws {
    guard mappingVersion > 0 else {
      throw FinanceKitPublisherConfigurationError.invalidMapping
    }
    self.sourceAccountID = sourceAccountID
    self.lineageID = lineageID
    self.mappingVersion = mappingVersion
  }

  private enum CodingKeys: String, CodingKey {
    case sourceAccountID = "source_account_id", lineageID = "lineage_id", mappingVersion = "mapping_version"
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    try self.init(
      sourceAccountID: container.decode(UUID.self, forKey: .sourceAccountID),
      lineageID: container.decode(UUID.self, forKey: .lineageID),
      mappingVersion: container.decode(Int.self, forKey: .mappingVersion)
    )
  }
}
