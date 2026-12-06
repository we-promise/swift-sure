import Foundation

public struct FinanceKitSourceAccount: Codable, Equatable, Sendable {
  public enum Kind: String, Codable, Sendable {
    case asset
    case liability
  }

  public var sourceID: UUID
  public var lineageID: UUID
  public var mappingVersion: Int
  public var displayName: String
  public var institutionName: String
  public var accountDescription: String?
  public var currency: String
  public var kind: Kind
  public var openingDate: Date?

  private enum CodingKeys: String, CodingKey {
    case sourceID = "source_id"
    case lineageID = "lineage_id"
    case mappingVersion = "mapping_version"
    case displayName = "display_name"
    case institutionName = "institution_name"
    case accountDescription = "account_description"
    case currency
    case kind
    case openingDate = "opening_date"
  }

  public init(
    sourceID: UUID,
    lineageID: UUID,
    mappingVersion: Int,
    displayName: String,
    institutionName: String,
    accountDescription: String? = nil,
    currency: String,
    kind: Kind,
    openingDate: Date? = nil
  ) {
    self.sourceID = sourceID
    self.lineageID = lineageID
    self.mappingVersion = mappingVersion
    self.displayName = displayName
    self.institutionName = institutionName
    self.accountDescription = accountDescription
    self.currency = currency
    self.kind = kind
    self.openingDate = openingDate
  }
}
