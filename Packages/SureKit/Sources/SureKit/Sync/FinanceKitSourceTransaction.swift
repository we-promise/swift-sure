import Foundation

public struct FinanceKitSourceTransaction: Codable, Equatable, Sendable {
  public var sourceID: UUID
  public var sourceAccountID: UUID
  public var lineageID: UUID
  public var mappingVersion: Int
  public var amount: FinanceKitSourceMoney
  public var foreignAmount: FinanceKitSourceMoney?
  public var foreignExchangeRate: String?
  public var transactionDescription: String
  public var originalTransactionDescription: String
  public var merchantName: String?
  public var merchantCategoryCode: Int16?
  public var transactionType: String
  public var status: String
  public var transactedAt: Date
  public var postedAt: Date?

  private enum CodingKeys: String, CodingKey {
    case sourceID = "source_id"
    case sourceAccountID = "source_account_id"
    case lineageID = "lineage_id"
    case mappingVersion = "mapping_version"
    case amount
    case foreignAmount = "foreign_amount"
    case foreignExchangeRate = "foreign_exchange_rate"
    case transactionDescription = "transaction_description"
    case originalTransactionDescription = "original_transaction_description"
    case merchantName = "merchant_name"
    case merchantCategoryCode = "merchant_category_code"
    case transactionType = "transaction_type"
    case status
    case transactedAt = "transacted_at"
    case postedAt = "posted_at"
  }

  public init(
    sourceID: UUID,
    sourceAccountID: UUID,
    lineageID: UUID,
    mappingVersion: Int,
    amount: FinanceKitSourceMoney,
    foreignAmount: FinanceKitSourceMoney? = nil,
    foreignExchangeRate: String? = nil,
    transactionDescription: String,
    originalTransactionDescription: String,
    merchantName: String? = nil,
    merchantCategoryCode: Int16? = nil,
    transactionType: String,
    status: String,
    transactedAt: Date,
    postedAt: Date? = nil
  ) {
    self.sourceID = sourceID
    self.sourceAccountID = sourceAccountID
    self.lineageID = lineageID
    self.mappingVersion = mappingVersion
    self.amount = amount
    self.foreignAmount = foreignAmount
    self.foreignExchangeRate = foreignExchangeRate
    self.transactionDescription = transactionDescription
    self.originalTransactionDescription = originalTransactionDescription
    self.merchantName = merchantName
    self.merchantCategoryCode = merchantCategoryCode
    self.transactionType = transactionType
    self.status = status
    self.transactedAt = transactedAt
    self.postedAt = postedAt
  }
}
