import Foundation
import SwiftData

/// The first on-disk shape of the ledger. A change to any stored property
/// needs a new schema version and a stage in `LocalLedgerMigrationPlan`.
enum LocalLedgerSchemaV1: VersionedSchema {
  static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

  static var models: [any PersistentModel.Type] {
    [TransactionEntity.self, WalletCheckpointEntity.self]
  }

  @Model
  final class TransactionEntity {
    #Index<TransactionEntity>([\.accountID, \.effectiveDate])

    @Attribute(.unique) var id: UUID
    var accountID: UUID
    var minorUnits: Int64
    var currencyCode: String
    var isCredit: Bool
    var transactionDescription: String
    var merchantName: String?
    var typeRawValue: String
    var statusRawValue: String
    var transactedAt: Date
    var postedAt: Date?
    /// `postedAt ?? transactedAt`, stored so date-range reads use the index.
    var effectiveDate: Date

    init(_ transaction: LocalLedgerTransaction) {
      id = transaction.id
      accountID = transaction.accountID
      minorUnits = transaction.amount.minorUnits
      currencyCode = transaction.amount.currency.rawValue
      isCredit = transaction.isCredit
      transactionDescription = transaction.transactionDescription
      merchantName = transaction.merchantName
      typeRawValue = transaction.type.rawValue
      statusRawValue = transaction.status.rawValue
      transactedAt = transaction.transactedAt
      postedAt = transaction.postedAt
      effectiveDate = transaction.effectiveDate
    }

    func update(with transaction: LocalLedgerTransaction) {
      accountID = transaction.accountID
      minorUnits = transaction.amount.minorUnits
      currencyCode = transaction.amount.currency.rawValue
      isCredit = transaction.isCredit
      transactionDescription = transaction.transactionDescription
      merchantName = transaction.merchantName
      typeRawValue = transaction.type.rawValue
      statusRawValue = transaction.status.rawValue
      transactedAt = transaction.transactedAt
      postedAt = transaction.postedAt
      effectiveDate = transaction.effectiveDate
    }

    func record() throws -> LocalLedgerTransaction {
      guard let currency = CurrencyCode(currencyCode) else {
        throw LocalLedgerError.corruptRecord
      }
      // A type or status written by a newer build reads as unknown instead of
      // making the whole account unreadable.
      return LocalLedgerTransaction(
        id: id,
        accountID: accountID,
        amount: Money(minorUnits: minorUnits, currency: currency),
        isCredit: isCredit,
        transactionDescription: transactionDescription,
        merchantName: merchantName,
        type: LocalLedgerTransactionType(rawValue: typeRawValue) ?? .unknown,
        status: LocalLedgerTransactionStatus(rawValue: statusRawValue) ?? .unknown,
        transactedAt: transactedAt,
        postedAt: postedAt
      )
    }
  }

  /// A single row. It lives beside the transactions so both are saved in one
  /// write.
  @Model
  final class WalletCheckpointEntity {
    var data: Data
    var importedAt: Date

    init(data: Data, importedAt: Date) {
      self.data = data
      self.importedAt = importedAt
    }
  }
}

enum LocalLedgerMigrationPlan: SchemaMigrationPlan {
  static var schemas: [any VersionedSchema.Type] { [LocalLedgerSchemaV1.self] }
  static var stages: [MigrationStage] { [] }
}
