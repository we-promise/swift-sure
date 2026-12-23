import Foundation

/// Builds the live publishing stack and runs one synchronisation pass.
///
/// The foreground trigger needs the outcome and the failure; the background
/// extension must never log either. `run` serves the first, `runQuietly` the
/// second, so both paths share one assembly of the stack.
public struct FinanceKitSyncRunner: Sendable {
  public var makeEnvironment: @Sendable () throws -> FinanceKitPublisherEnvironment = {
    try FinanceKitPublisherEnvironment.live()
  }
  public var entitlementReader = FinanceKitBackgroundEntitlementReader()
  private let previewAvailable: @Sendable () async -> Bool

  public init(
    makeEnvironment: @escaping @Sendable () throws -> FinanceKitPublisherEnvironment = {
      try FinanceKitPublisherEnvironment.live()
    },
    entitlementReader: FinanceKitBackgroundEntitlementReader = FinanceKitBackgroundEntitlementReader(),
    previewAvailable: @escaping @Sendable () async -> Bool = { await PrereleaseBuild.detect() }
  ) {
    self.makeEnvironment = makeEnvironment
    self.entitlementReader = entitlementReader
    self.previewAvailable = previewAvailable
  }

  /// Passing an empty `changedTypes` collects everything since the checkpoint.
  @discardableResult
  public func run(
    changedTypes: Set<FinanceKitBackgroundDataType>
  ) async throws -> FinanceKitSyncOutcome {
    guard await previewAvailable() else { return .notConfigured }
    let environment = try makeEnvironment()
    let revocationStore = FinanceKitPublisherRevocationStore(
      fileURL: environment.revocationURL
    )
    guard !revocationStore.isRevoked else { throw FinanceKitBatchUploadError.publisherRevoked }
    let stateStore = FinanceKitPublisherStateFileStore(fileURL: environment.stateURL)
    let credentialStore = FinanceKitPublisherCredentialStore(
      accessGroup: environment.keychainAccessGroup
    )

    let gate = BackendAccessGate()
    gate.update(expiration: await entitlementReader.expiration())
    let engine = FinanceKitSyncEngine(
      stateStore: stateStore,
      collector: FinanceKitHistoryChangeCollector(),
      makeUploader: { configuration in
        try gate.check()
        guard !revocationStore.isRevoked else { throw FinanceKitBatchUploadError.publisherRevoked }
        guard let credential = try credentialStore.credential(for: configuration.publisherID) else {
          throw FinanceKitSyncError.invalidState
        }
        return FinanceKitHTTPBatchUploader.live(
          gate: gate,
          credential: credential,
          canUpload: {
            !revocationStore.isRevoked &&
              (try? credentialStore.credential(for: configuration.publisherID)) == credential
          }
        )
      },
      processLock: FinanceKitProcessLock(url: environment.lockURL)
    )
    return try await engine.synchronize(changedTypes: changedTypes)
  }

  public func runQuietly(changedTypes: Set<FinanceKitBackgroundDataType>) async {
    do {
      _ = try await run(changedTypes: changedTypes)
    } catch {
      // The extension never logs credentials, payloads, account identifiers, or financial data.
      // Unacknowledged state remains in the protected outbox for the next delivery.
    }
  }
}
