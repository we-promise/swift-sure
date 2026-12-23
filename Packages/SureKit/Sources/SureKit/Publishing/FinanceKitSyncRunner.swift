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
  private let walletPermission: @Sendable ([UUID]) async -> Bool
  private let previewAvailable: @Sendable () async -> Bool

  public init(
    makeEnvironment: @escaping @Sendable () throws -> FinanceKitPublisherEnvironment = {
      try FinanceKitPublisherEnvironment.live()
    },
    entitlementReader: FinanceKitBackgroundEntitlementReader = FinanceKitBackgroundEntitlementReader(),
    previewAvailable: @escaping @Sendable () async -> Bool = { await PrereleaseBuild.detect() },
    walletPermission: @escaping @Sendable ([UUID]) async -> Bool = { await FinanceKitSharingPermission.allows($0) }
  ) {
    self.makeEnvironment = makeEnvironment
    self.entitlementReader = entitlementReader
    self.previewAvailable = previewAvailable
    self.walletPermission = walletPermission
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

    guard let approved = try await stateStore.load().approvedConfiguration else { return .notConfigured }
    let permission = walletPermission
    guard await permission(approved.consent.selectedSourceAccountIDs) else { return .notConfigured }
    let gate = BackendAccessGate()
    if !SureDemoServer.matchesBaseURL(approved.serverURL) {
      gate.update(expiration: await entitlementReader.expiration())
    }
    let engine = FinanceKitSyncEngine(
      stateStore: stateStore,
      collector: FinanceKitHistoryChangeCollector(),
      makeUploader: { configuration in
        // The engine reloads state while holding the lock. Do not carry
        // permission from the earlier snapshot into a different publisher.
        guard approved == configuration else { throw CancellationError() }
        try gate.check(for: configuration.serverURL)
        guard !revocationStore.isRevoked else { throw FinanceKitBatchUploadError.publisherRevoked }
        guard let credential = try credentialStore.credential(for: configuration.publisherID) else {
          throw FinanceKitSyncError.invalidState
        }
        return FinanceKitHTTPBatchUploader.live(
          gate: gate,
          credential: credential,
          canUpload: {
            guard await permission(configuration.consent.selectedSourceAccountIDs) else { return false }
            return !revocationStore.isRevoked &&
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
