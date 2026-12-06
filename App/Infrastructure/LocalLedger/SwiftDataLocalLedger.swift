import Foundation
import SwiftData

@ModelActor
actor SwiftDataLocalLedger: LocalLedger {
  private typealias TransactionEntity = LocalLedgerSchemaV1.TransactionEntity
  private typealias WalletCheckpointEntity = LocalLedgerSchemaV1.WalletCheckpointEntity

  /// SQLite caps the number of values one query can bind.
  private static let lookupBatchSize = 500

  /// Opens the ledger file, creating it and its directory when missing.
  ///
  /// The file keeps the platform's default protection, which leaves it
  /// readable after the first unlock so a later background import can write
  /// to it. It is never mirrored to CloudKit.
  static func open(at storeURL: URL, fileManager: FileManager = .default) throws -> SwiftDataLocalLedger {
    try fileManager.createDirectory(
      at: storeURL.deletingLastPathComponent(),
      withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700]
    )
    let schema = Schema(versionedSchema: LocalLedgerSchemaV1.self)
    let configuration = ModelConfiguration(schema: schema, url: storeURL, cloudKitDatabase: .none)
    return try make(schema: schema, configuration: configuration)
  }

  static func inMemory() throws -> SwiftDataLocalLedger {
    let schema = Schema(versionedSchema: LocalLedgerSchemaV1.self)
    let configuration = ModelConfiguration(
      UUID().uuidString, schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none
    )
    return try make(schema: schema, configuration: configuration)
  }

  private static func make(schema: Schema, configuration: ModelConfiguration) throws -> SwiftDataLocalLedger {
    SwiftDataLocalLedger(modelContainer: try ModelContainer(
      for: schema,
      migrationPlan: LocalLedgerMigrationPlan.self,
      configurations: configuration
    ))
  }

  func walletCheckpoint() throws -> WalletLedgerCheckpoint? {
    try checkpointEntity().map { WalletLedgerCheckpoint(data: $0.data, importedAt: $0.importedAt) }
  }

  func apply(_ changes: WalletLedgerChanges, importedAt: Date) throws {
    do {
      var incoming: [UUID: LocalLedgerTransaction] = [:]
      for transaction in changes.upserted { incoming[transaction.id] = transaction }
      let deletedIDs = Set(changes.deletedIDs)
      let stored = try entities(withIDs: Array(Set(incoming.keys).union(deletedIDs)))

      for (id, transaction) in incoming {
        if let entity = stored[id] {
          entity.update(with: transaction)
        } else {
          modelContext.insert(TransactionEntity(transaction))
        }
      }
      for id in deletedIDs {
        if let entity = stored[id] { modelContext.delete(entity) }
      }

      if let checkpoint = try checkpointEntity() {
        checkpoint.data = changes.nextCheckpoint
        checkpoint.importedAt = importedAt
      } else {
        modelContext.insert(WalletCheckpointEntity(data: changes.nextCheckpoint, importedAt: importedAt))
      }
      try modelContext.save()
    } catch {
      modelContext.rollback()
      throw error
    }
  }

  func transactions(accountIDs: Set<UUID>?, in interval: DateInterval) throws -> [LocalLedgerTransaction] {
    let start = interval.start
    let end = interval.end
    let predicate: Predicate<TransactionEntity>
    if let accountIDs {
      let ids = Array(accountIDs)
      predicate = #Predicate {
        ids.contains($0.accountID) && $0.effectiveDate >= start && $0.effectiveDate < end
      }
    } else {
      predicate = #Predicate { $0.effectiveDate >= start && $0.effectiveDate < end }
    }
    let descriptor = FetchDescriptor<TransactionEntity>(
      predicate: predicate,
      sortBy: [SortDescriptor(\.effectiveDate, order: .reverse)]
    )
    return try modelContext.fetch(descriptor).map { try $0.record() }
  }

  func removeAll() throws {
    do {
      try modelContext.delete(model: TransactionEntity.self)
      try modelContext.delete(model: WalletCheckpointEntity.self)
      try modelContext.save()
    } catch {
      modelContext.rollback()
      throw error
    }
  }

  private func checkpointEntity() throws -> WalletCheckpointEntity? {
    try modelContext.fetch(FetchDescriptor<WalletCheckpointEntity>()).first
  }

  private func entities(withIDs ids: [UUID]) throws -> [UUID: TransactionEntity] {
    var found: [UUID: TransactionEntity] = [:]
    for batchStart in stride(from: 0, to: ids.count, by: Self.lookupBatchSize) {
      let batch = Array(ids[batchStart..<min(batchStart + Self.lookupBatchSize, ids.count)])
      let descriptor = FetchDescriptor<TransactionEntity>(predicate: #Predicate { batch.contains($0.id) })
      for entity in try modelContext.fetch(descriptor) { found[entity.id] = entity }
    }
    return found
  }
}
