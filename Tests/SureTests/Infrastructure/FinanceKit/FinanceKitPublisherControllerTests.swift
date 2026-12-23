import Foundation
import Testing
@testable import Sure
import SureKit

@Suite("FinanceKit publisher lifecycle")
struct FinanceKitPublisherControllerTests {
  @Test("A demo publisher needs an explicit public review, including on extension wakes")
  func demoRequiresReview() async throws {
    let environment = environment()
    defer { try? FileManager.default.removeItem(at: environment.stateURL.deletingLastPathComponent()) }
    let store = FinanceKitPublisherStateFileStore(fileURL: environment.stateURL)
    let credentials = PublisherCredentials()
    var demo = try configuration()
    demo.serverURL = SureDemoServer.baseURL
    demo.uploadURL = SureDemoServer.baseURL.appending(path: demo.uploadURL.path)
    let configured = demo
    let ids = configured.consent.selectedSourceAccountIDs
    #expect(throws: FinanceKitPublisherConfigurationError.invalidConsent) {
      try FinanceKitSharingApproval(serverURL: configured.serverURL, accountIDs: ids, grantedAt: testReadDate)
    }
    struct OldReview: Encodable {
      let serverURL: URL
      let consent: FinanceKitUploadConsent
    }
    let data = try JSONEncoder().encode(OldReview(serverURL: configured.serverURL, consent: configured.consent))
    let legacy = try JSONDecoder().decode(FinanceKitSharingApproval.self, from: data)
    var state = FinanceKitPublisherState.empty
    state.sharingApproval = legacy
    state.configuration = configured
    try await store.save(state)
    let gate = BackendAccessGate()
    gate.update(expiration: .distantFuture)
    let blocked = FinanceKitPublisherController(gate: gate, previewAvailable: { true },
      walletPermission: { _ in Issue.record("Unreviewed account read"); return false },
      makeEnvironment: { environment }, makeCredentialStore: { _ in credentials })
    #expect(await blocked.sharingApproval() == nil)
    await blocked.resumeIfConfigured()
    let runner = FinanceKitSyncRunner(makeEnvironment: { environment }, previewAvailable: { true },
      walletPermission: { _ in Issue.record("Unreviewed extension read"); return false })
    #expect(try await runner.run(changedTypes: []) == .notConfigured)
    gate.update(expiration: nil)
    let reviewed = try FinanceKitSharingApproval(serverURL: configured.serverURL, accountIDs: ids,
      grantedAt: testReadDate, publicDemoAcknowledged: true)
    let approved = FinanceKitPublisherController(gate: gate, previewAvailable: { true },
      walletPermission: { $0 == ids }, makeCollector: { UnavailablePublisherCollector() },
      makeEnvironment: { environment }, makeCredentialStore: { _ in credentials },
      remoteRenew: { _ in (configured, "renewed") })
    try await approved.install(configuration: configured, credential: "fixture", approval: reviewed)
    #expect(await approved.sharingApproval() == reviewed)
    try await approved.renewCredential()
    #expect(!gate.isAllowed)
    let denied = FinanceKitSyncRunner(makeEnvironment: { environment }, previewAvailable: { true },
      walletPermission: { selected in
        #expect(selected == ids)
        return false
      })
    #expect(try await denied.run(changedTypes: []) == .notConfigured)
    #expect(try await store.load().sharingApproval == reviewed)
  }

  @Test("A production or unverified build leaves both publisher entry points idle")
  func previewOnly() async throws {
    let environment = environment()
    defer { try? FileManager.default.removeItem(at: environment.stateURL.deletingLastPathComponent()) }
    let store = FinanceKitPublisherStateFileStore(fileURL: environment.stateURL)
    let configuration = try configuration()
    let state = pendingState(configuration)
    try await store.save(state)
    let gate = BackendAccessGate()
    gate.update(expiration: .distantFuture)
    let controller = FinanceKitPublisherController(gate: gate, previewAvailable: { false },
      makeCollector: { Issue.record("Unexpected collection"); return UnexpectedPublisherCollector() },
      makeEnvironment: { environment }, makeCredentialStore: { _ in PublisherCredentials() })
    await controller.resumeIfConfigured()
    await #expect(throws: FinanceKitSyncError.invalidState) {
      try await controller.install(configuration: configuration, credential: "unused", approval: approval(configuration))
    }
    await #expect(throws: FinanceKitSyncError.invalidState) { try await controller.repair() }
    await #expect(throws: FinanceKitSyncError.invalidState) { try await controller.renewCredential() }
    #expect(try await store.load() == state)
    let runner = FinanceKitSyncRunner(makeEnvironment: {
      Issue.record("Background runner opened the publisher")
      return environment
    }, previewAvailable: { false })
    #expect(try await runner.run(changedTypes: []) == .notConfigured)
  }

  @Test @MainActor func startupTracksConfiguredSyncAttempts() async throws {
    let environment = environment()
    defer { try? FileManager.default.removeItem(at: environment.stateURL.deletingLastPathComponent()) }
    let stateStore = FinanceKitPublisherStateFileStore(fileURL: environment.stateURL)
    let gate = BackendAccessGate()
    gate.update(expiration: .distantFuture)
    let credentials = PublisherCredentials()
    try credentials.removeAllCredentials()
    let analytics = StartupSyncTrackingSpy()
    let controller = FinanceKitPublisherController(gate: gate,
      syncTracking: FinanceKitSyncTracking { analytics.stages.append($0) },
      walletPermission: { _ in true }, makeCollector: { UnexpectedPublisherCollector() },
      makeEnvironment: { environment },
      makeCredentialStore: { _ in credentials })

    await controller.resumeIfConfigured()
    #expect(analytics.stages.isEmpty)

    var state = FinanceKitPublisherState.empty
    let configured = try configuration()
    state.configuration = configured
    try await stateStore.save(state)
    await controller.resumeIfConfigured()
    #expect(analytics.stages.isEmpty)
    state.sharingApproval = approval(configured)
    try await stateStore.save(state)
    await controller.resumeIfConfigured()
    #expect(analytics.stages == [.started, .failed])
  }

  @Test("Consent withdrawal fences uploads and preserves only retry metadata after a remote failure")
  func consentWithdrawalRetries() async throws {
    let environment = environment()
    defer { try? FileManager.default.removeItem(at: environment.stateURL.deletingLastPathComponent()) }
    let store = FinanceKitPublisherStateFileStore(fileURL: environment.stateURL)
    let state = pendingState(try configuration())
    try await store.save(state)
    let credentials = PublisherCredentials()
    let first = FinanceKitPublisherController(gate: BackendAccessGate(), makeEnvironment: { environment },
      makeCredentialStore: { _ in credentials }, remoteDisconnect: { id in
        #expect(id.connectionID == state.configuration?.connectionID)
        #expect(id.serverURL == state.configuration?.serverURL)
        #expect(FinanceKitPublisherRevocationStore(fileURL: environment.revocationURL).isRevoked)
        #expect(credentials.isEmpty)
        throw URLError(.notConnectedToInternet)
      })
    await #expect(throws: URLError.self) { try await first.stopKeepingHistory() }
    let pending = try await store.load()
    #expect(pending.consentWithdrawalPending == true)
    #expect(pending.pendingCapture == nil)
    #expect(pending.sharingApproval == nil)
    #expect(pending.checkpoint == nil)
    #expect(pending.configuration == nil)
    #expect(pending.pendingDisconnections?.map(\.connectionID) == [state.configuration!.connectionID])
    #expect(await first.configuredConnectionID() == nil)
    let restored = BackendAccessGate()
    let retry = FinanceKitPublisherController(gate: restored, walletPermission: { _ in true }, makeEnvironment: { environment },
      makeCredentialStore: { _ in credentials }, remoteDisconnect: { id in
        #expect(id.connectionID == state.configuration?.connectionID)
        #expect(id.serverURL == state.configuration?.serverURL)
      })
    #expect(await retry.hasPendingConsentWithdrawal())
    restored.update(expiration: .distantFuture)
    await retry.resumeIfConfigured()
    #expect(await retry.sharingApproval() == nil)
    #expect(await retry.configuredConnectionID() == nil)
    await #expect(throws: FinanceKitBatchUploadError.publisherRevoked) { try await retry.renewCredential() }
    #expect(try await store.load() == pending)
    try await retry.stopKeepingHistory()
    #expect(try await store.load() == .empty)
    await retry.resumeIfConfigured()
    #expect(await retry.configuredConnectionID() == nil)
    #expect(await retry.hasPendingConsentWithdrawal() == false)
  }

  @Test("A rejected saved batch is inspected after relaunch without upload or mutation")
  func inspectRejectedBatch() async throws {
    let environment = environment()
    defer { try? FileManager.default.removeItem(at: environment.stateURL.deletingLastPathComponent()) }
    let store = FinanceKitPublisherStateFileStore(fileURL: environment.stateURL)
    var state = pendingState(try configuration())
    state.requiresRepair = true
    state.batchRejection = .invalidPayload
    state.pendingCapture?.batches[0].body = try APIFixture.data(named: "financekit-booked-missing-posted-at")
    try await store.save(state)
    let controller = FinanceKitPublisherController(gate: BackendAccessGate(), makeEnvironment: { environment })
    #expect(await controller.batchValidationIssue() == .init(eventIndex: 0, field: .postedAt, rule: .requiredForBooked))
    #expect(try await store.load() == state)
    try FinanceKitPublisherRevocationStore(fileURL: environment.revocationURL).revoke()
    #expect(await controller.batchValidationIssue() == nil)
  }

  @Test("A failed enrollment rollback survives relaunch without a publisher")
  func partialEnrollmentCleanup() async throws {
    let environment = environment()
    defer { try? FileManager.default.removeItem(at: environment.stateURL.deletingLastPathComponent()) }
    let credentials = PublisherCredentials()
    let calls = PublisherDisconnectCalls()
    let controller = FinanceKitPublisherController(gate: BackendAccessGate(), makeEnvironment: { environment })
    let configuration = try configuration()
    let target = FinanceKitDisconnectTarget(connectionID: configuration.connectionID, serverURL: configuration.serverURL)
    try await controller.setPendingDisconnection(target, pending: true)
    try await controller.setPendingDisconnection(target, pending: false)
    let store = FinanceKitPublisherStateFileStore(fileURL: environment.stateURL)
    #expect(try await store.load() == .empty)
    try await controller.setPendingDisconnection(target, pending: true)
    try await controller.setPendingDisconnection(target, pending: true)
    let relaunched = FinanceKitPublisherController(gate: BackendAccessGate(), makeEnvironment: { environment },
      makeCredentialStore: { _ in credentials }, remoteDisconnect: { await calls.record($0) })
    try await relaunched.disconnect()
    #expect(await calls.targets == [target])
    #expect(try await store.load() == .empty)
  }

  @Test("Failed remote disconnects retain only a retry target and succeed after relaunch")
  func remoteFailureRetriesAfterRelaunch() async throws {
    let environment = environment()
    defer { try? FileManager.default.removeItem(at: environment.stateURL.deletingLastPathComponent()) }
    let credentials = PublisherCredentials()
    let store = FinanceKitPublisherStateFileStore(fileURL: environment.stateURL)
    let configuration = try configuration()
    let state = pendingState(configuration)
    let target = FinanceKitDisconnectTarget(connectionID: configuration.connectionID, serverURL: configuration.serverURL)
    var expected = FinanceKitPublisherState.empty
    expected.pendingDisconnections = [target]
    let minimalState = expected
    try await store.save(state)
    let failedCalls = PublisherDisconnectCalls()
    let controller = FinanceKitPublisherController(gate: BackendAccessGate(), makeEnvironment: { environment },
      makeCredentialStore: { _ in credentials }, remoteDisconnect: { target in
        await failedCalls.record(target)
        #expect(try await store.load() == minimalState)
        #expect(credentials.isEmpty)
        throw URLError(.notConnectedToInternet)
      })
    #expect(await controller.configuredConnectionID() == configuration.connectionID)
    await #expect(throws: URLError.self) { try await controller.disconnect() }
    await #expect(throws: URLError.self) { try await controller.disconnect() }
    #expect(await failedCalls.targets == [target, target])
    #expect(credentials.isEmpty)
    #expect(try await store.load() == minimalState)
    #expect(await controller.configuredConnectionID() == nil)
    #expect(FinanceKitPublisherRevocationStore(fileURL: environment.revocationURL).isRevoked)

    let successfulCalls = PublisherDisconnectCalls()
    let relaunched = FinanceKitPublisherController(gate: BackendAccessGate(), makeEnvironment: { environment },
      makeCredentialStore: { _ in credentials }, remoteDisconnect: { await successfulCalls.record($0) })
    #expect(await relaunched.configuredConnectionID() == nil)
    try await relaunched.disconnect()
    #expect(await successfulCalls.targets == [target])
    #expect(try await store.load() == .empty)
    try await relaunched.disconnect()
    #expect(await successfulCalls.targets == [target])
  }

  @Test("A new publisher preserves older cleanup targets, and successful targets are removed independently")
  func installingPreservesDisconnectRetries() async throws {
    let environment = environment()
    defer { try? FileManager.default.removeItem(at: environment.stateURL.deletingLastPathComponent()) }
    let credentials = PublisherCredentials()
    let store = FinanceKitPublisherStateFileStore(fileURL: environment.stateURL)
    let configuration = try configuration()
    let oldTarget = FinanceKitDisconnectTarget(connectionID: UUID(uuidString: "20000000-0000-4000-8000-000000000099")!,
      serverURL: URL(string: "https://previous.sure.example")!)
    var previous = FinanceKitPublisherState.empty
    previous.pendingDisconnections = [oldTarget]
    try await store.save(previous)
    let gate = BackendAccessGate()
    gate.update(expiration: .distantFuture)
    let calls = PublisherDisconnectCalls()
    let controller = FinanceKitPublisherController(gate: gate, walletPermission: { _ in true }, makeCollector: { UnavailablePublisherCollector() }, makeEnvironment: { environment },
      makeCredentialStore: { _ in credentials }, remoteDisconnect: { target in
        await calls.record(target)
        if target == oldTarget { throw CancellationError() }
      })
    try await controller.install(configuration: configuration, credential: "synthetic-publisher-secret", approval: approval(configuration))
    #expect(try await store.load().pendingDisconnections == [oldTarget])
    await #expect(throws: CancellationError.self) { try await controller.disconnect() }
    #expect(await calls.targets == [oldTarget, FinanceKitDisconnectTarget(connectionID: configuration.connectionID, serverURL: configuration.serverURL)])
    #expect(try await store.load() == previous)
    #expect(credentials.isEmpty)
  }

  @Test("An unreadable state does not prevent deletion of local financial records")
  func corruptStateIsDeleted() async throws {
    let environment = environment()
    defer { try? FileManager.default.removeItem(at: environment.stateURL.deletingLastPathComponent()) }
    try FileManager.default.createDirectory(at: environment.stateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("invalid-json".utf8).write(to: environment.stateURL)
    let credentials = PublisherCredentials()
    let controller = FinanceKitPublisherController(gate: BackendAccessGate(), makeEnvironment: { environment },
      makeCredentialStore: { _ in credentials })
    await #expect(throws: FinanceKitSyncError.invalidState) { try await controller.disconnect() }
    #expect(credentials.isEmpty)
    #expect(!FileManager.default.fileExists(atPath: environment.stateURL.path))
  }

  @Test("A failed marker write synchronously invalidates the shared credential")
  func markerFailureInvalidatesCredential() throws {
    var environment = environment()
    let folder = environment.stateURL.deletingLastPathComponent()
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let obstruction = folder.appendingPathComponent("not-a-directory")
    try Data().write(to: obstruction)
    environment.revocationURL = obstruction.appendingPathComponent("revoked")
    let fixedEnvironment = environment
    let credentials = PublisherCredentials()
    let controller = FinanceKitPublisherController(gate: BackendAccessGate(), makeEnvironment: { fixedEnvironment },
      makeCredentialStore: { _ in credentials })
    try controller.blockBackgroundDelivery()
    #expect(credentials.isEmpty)
    #expect(!FinanceKitPublisherRevocationStore(fileURL: environment.revocationURL).isRevoked)
  }

  @Test("Revoked configuration never becomes an active connection after relaunch")
  func revokedConfigurationIsHidden() async throws {
    let environment = environment()
    defer { try? FileManager.default.removeItem(at: environment.stateURL.deletingLastPathComponent()) }
    var state = FinanceKitPublisherState.empty
    state.configuration = try configuration()
    state.requiresRepair = true
    try await FinanceKitPublisherStateFileStore(fileURL: environment.stateURL).save(state)
    let credentials = PublisherCredentials()
    let controller = FinanceKitPublisherController(gate: BackendAccessGate(), makeEnvironment: { environment },
      makeCredentialStore: { _ in credentials })
    #expect(await controller.requiresRepair())
    try controller.blockBackgroundDelivery()
    #expect(await controller.configuredConnectionID() == nil)
  }

  @Test("Rotation locks uploads before contacting Sure and preserves the pending stream")
  func renewalIsExclusive() async throws {
    let environment = environment()
    defer { try? FileManager.default.removeItem(at: environment.stateURL.deletingLastPathComponent()) }
    let configuration = try configuration()
    let state = pendingState(configuration)
    let store = FinanceKitPublisherStateFileStore(fileURL: environment.stateURL)
    try await store.save(state)
    let credentials = PublisherCredentials()
    let barrier = PublisherRotationBarrier()
    let gate = BackendAccessGate()
    gate.update(expiration: .distantFuture)
    let controller = FinanceKitPublisherController(gate: gate, walletPermission: { _ in true }, makeEnvironment: { environment },
      makeCredentialStore: { _ in credentials }, remoteRenew: { connectionID in
        #expect(connectionID == configuration.connectionID)
        await barrier.wait()
        return (configuration, "rotated-publisher-secret")
      })
    let renewal = Task { try await controller.renewCredential() }
    await barrier.waitUntilStarted()
    await #expect(throws: FinanceKitProcessLockError.self) { try await controller.renewCredential() }
    #expect(throws: FinanceKitProcessLockError.self) { try FinanceKitProcessLock(url: environment.lockURL).acquire() }
    #expect(await barrier.calls == 1)
    await barrier.resume()
    try await renewal.value
    #expect(try await store.load() == state)
    #expect(try credentials.credential(for: configuration.publisherID) == "rotated-publisher-secret")
  }

  @Test("An active upload prevents remote credential rotation")
  func busyUploadPreventsRotation() async throws {
    let environment = environment()
    defer { try? FileManager.default.removeItem(at: environment.stateURL.deletingLastPathComponent()) }
    let gate = BackendAccessGate()
    gate.update(expiration: .distantFuture)
    let controller = FinanceKitPublisherController(gate: gate, walletPermission: { _ in true }, makeEnvironment: { environment }, remoteRenew: { _ in
      Issue.record("Must not invalidate the credential during an upload")
      throw FinanceKitSyncError.invalidState
    })
    let uploadLock = try FinanceKitProcessLock(url: environment.lockURL).acquire()
    defer { _ = uploadLock }
    await #expect(throws: FinanceKitProcessLockError.self) { try await controller.renewCredential() }
    await #expect(throws: FinanceKitProcessLockError.self) { try await controller.repair() }
  }

  @Test("A rejected batch is retried unchanged with the renewed credential after relaunch")
  func renewalReplaysExactBatch() async throws {
    let environment = environment()
    defer { try? FileManager.default.removeItem(at: environment.stateURL.deletingLastPathComponent()) }
    let configuration = try configuration()
    let state = pendingState(configuration)
    let store = FinanceKitPublisherStateFileStore(fileURL: environment.stateURL)
    try await store.save(state)
    let credentials = PublisherCredentials()
    let gate = BackendAccessGate()
    gate.update(expiration: .distantFuture)
    let controller = FinanceKitPublisherController(gate: gate, walletPermission: { _ in true }, makeEnvironment: { environment },
      makeCredentialStore: { _ in credentials }, remoteRenew: { _ in (configuration, "new-publisher-secret") })
    let transport = HTTPDataTransportStub([
      try .http(fixture: "financekit-publisher-unauthorized", status: 401),
      try .http(fixture: "financekit-receipt-accepted", status: 202),
      try .http(fixture: "financekit-receipt-applied")
    ])
    let engine = FinanceKitSyncEngine(stateStore: store, collector: UnexpectedPublisherCollector(),
      makeUploader: { current in
        #expect(current == configuration)
        #expect(throws: FinanceKitProcessLockError.self) { try FinanceKitProcessLock(url: environment.lockURL).acquire() }
        return FinanceKitHTTPBatchUploader(dataTransport: transport,
          credential: try #require(try credentials.credential(for: current.publisherID)), waitBeforeStatusRetry: { _ in })
      }, processLock: FinanceKitProcessLock(url: environment.lockURL))
    await #expect(throws: FinanceKitBatchUploadError.publisherUnauthorized) { try await engine.synchronize() }
    try await controller.renewCredential()
    // Reload from disk as a restarted process would; renewal must retain bytes.
    #expect(try await FinanceKitPublisherStateFileStore(fileURL: environment.stateURL).load() == state)
    #expect(try await engine.synchronize() == .uploaded(1))
    let requests = await transport.requests()
    #expect(requests.map { $0.value(forHTTPHeaderField: "Authorization") } == [
      "Bearer test-only", "Bearer new-publisher-secret", "Bearer new-publisher-secret"
    ])
    #expect(requests[0].httpBody == requests[1].httpBody)
    #expect(requests[0].value(forHTTPHeaderField: "Idempotency-Key") == requests[1].value(forHTTPHeaderField: "Idempotency-Key"))
    #expect(requests[0].value(forHTTPHeaderField: "X-Sure-Payload-SHA256") == requests[1].value(forHTTPHeaderField: "X-Sure-Payload-SHA256"))
    let applied = try await store.load()
    #expect(applied.pendingCapture == nil)
    #expect(applied.nextSequence == 2)
    #expect(applied.checkpoint == state.pendingCapture?.nextCheckpoint)
  }

  @Test("Logout during rotation prevents the returned credential from being installed")
  func revocationDuringRotation() async throws {
    let environment = environment()
    defer { try? FileManager.default.removeItem(at: environment.stateURL.deletingLastPathComponent()) }
    let configuration = try configuration()
    let state = pendingState(configuration)
    let store = FinanceKitPublisherStateFileStore(fileURL: environment.stateURL)
    try await store.save(state)
    let credentials = PublisherCredentials()
    let barrier = PublisherRotationBarrier()
    let gate = BackendAccessGate()
    gate.update(expiration: .distantFuture)
    let controller = FinanceKitPublisherController(gate: gate, walletPermission: { _ in true }, makeEnvironment: { environment },
      makeCredentialStore: { _ in credentials }, remoteRenew: { _ in
        await barrier.wait()
        return (configuration, "must-not-be-installed")
      })
    let renewal = Task { try await controller.renewCredential() }
    await barrier.waitUntilStarted()
    try controller.blockBackgroundDelivery()
    await barrier.resume()
    await #expect(throws: FinanceKitBatchUploadError.publisherRevoked) { try await renewal.value }
    #expect(try credentials.credential(for: configuration.publisherID) == "test-only")
    #expect(await controller.configuredConnectionID() == nil)
  }

  @Test("Repair explicitly resets the old stream, while renewal rejects stream changes")
  func repairChangesStream() async throws {
    let environment = environment()
    defer { try? FileManager.default.removeItem(at: environment.stateURL.deletingLastPathComponent()) }
    let previous = try configuration()
    var replacement = previous
    replacement.generation += 1
    replacement.streamID = UUID(uuidString: "40000000-0000-4000-8000-000000000002")!
    let configuration = replacement
    var state = pendingState(previous)
    let cleanup = FinanceKitDisconnectTarget(connectionID: UUID(uuidString: "20000000-0000-4000-8000-000000000099")!,
      serverURL: previous.serverURL)
    state.pendingDisconnections = [cleanup]
    let store = FinanceKitPublisherStateFileStore(fileURL: environment.stateURL)
    try await store.save(state)
    let credentials = PublisherCredentials()
    let gate = BackendAccessGate()
    gate.update(expiration: .distantFuture)
    let controller = FinanceKitPublisherController(gate: gate, walletPermission: { _ in true }, makeEnvironment: { environment },
      makeCredentialStore: { _ in credentials }, remoteRenew: { _ in (configuration, "invalid-renewal") },
      remoteRepair: { _ in (configuration, "repaired-secret") })
    await #expect(throws: FinanceKitSyncError.invalidState) { try await controller.renewCredential() }
    #expect(try await store.load() == state)
    try await controller.repair()
    var expected = FinanceKitPublisherState.empty
    expected.configuration = configuration
    expected.sharingApproval = approval(configuration)
    expected.pendingDisconnections = [cleanup]
    #expect(try await store.load() == expected)
    #expect(try credentials.credential(for: configuration.publisherID) == "repaired-secret")
  }

  @Test("Repair cannot exchange the approved Wallet account for a different one")
  func changedScopeNeedsReview() async throws {
    let environment = environment()
    defer { try? FileManager.default.removeItem(at: environment.stateURL.deletingLastPathComponent()) }
    let previous = try configuration()
    let store = FinanceKitPublisherStateFileStore(fileURL: environment.stateURL)
    try await store.save(pendingState(previous))
    let gate = BackendAccessGate()
    gate.update(expiration: .distantFuture)
    let credentials = PublisherCredentials()
    let controller = FinanceKitPublisherController(gate: gate, walletPermission: { _ in true }, makeEnvironment: { environment },
      makeCredentialStore: { _ in credentials }, remoteRepair: { _ in
        var changed = previous
        changed.generation += 1
        changed.streamID = UUID(uuidString: "40000000-0000-4000-8000-000000000002")!
        let other = UUID(uuidString: "00000000-0000-4000-8000-000000000002")!
        changed.consent.selectedSourceAccountIDs = [other]
        changed.accountBindings[0].sourceAccountID = other
        return (changed, "unused")
      })
    await #expect(throws: FinanceKitSyncError.invalidState) { try await controller.repair() }
    let saved = try await store.load()
    #expect(saved.requiresRepair)
    #expect(saved.configuration == previous)
    #expect(saved.sharingApproval == approval(previous))
  }

  private func approval(_ configuration: FinanceKitPublisherConfiguration) -> FinanceKitSharingApproval {
    try! FinanceKitSharingApproval(serverURL: configuration.serverURL,
      accountIDs: configuration.consent.selectedSourceAccountIDs, grantedAt: configuration.consent.grantedAt)
  }

  private func pendingState(_ configuration: FinanceKitPublisherConfiguration) -> FinanceKitPublisherState {
    var state = FinanceKitPublisherState.empty
    state.configuration = configuration
    state.sharingApproval = approval(configuration)
    state.checkpoint = Data("prior-checkpoint".utf8)
    state.predecessorDigest = "prior-digest"
    state.lastAcceptedAt = Date(timeIntervalSince1970: 1_789_700_000)
    state.pendingCapture = .init(id: UUID(uuidString: "60000000-0000-4000-8000-000000000001")!,
      nextCheckpoint: Data("next-checkpoint".utf8), batches: [
        .init(id: UUID(uuidString: "50000000-0000-4000-8000-000000000001")!, sequence: 1,
          predecessorDigest: "prior-digest",
          payloadDigest: "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08", body: Data("{}".utf8))
      ], nextBatchIndex: 0)
    return state
  }

  private func environment() -> FinanceKitPublisherEnvironment {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    return .init(stateURL: folder.appendingPathComponent("state.json"), lockURL: folder.appendingPathComponent("lock"),
      revocationURL: folder.appendingPathComponent("revoked"), keychainAccessGroup: "test-only")
  }

  private func configuration() throws -> FinanceKitPublisherConfiguration {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .custom { decoder in
      let value = try decoder.singleValueContainer().decode(String.self)
      let formatter = ISO8601DateFormatter()
      formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
      return try #require(formatter.date(from: value))
    }
    return try decoder.decode(FinanceKitActivation.self, from: APIFixture.data(named: "financekit-activation")).configuration()
  }
}

@MainActor
private final class StartupSyncTrackingSpy {
  var stages: [FinanceKitSyncStage] = []
}

private final class PublisherCredentials: FinanceKitPublisherCredentialStoring, @unchecked Sendable {
  private let lock = NSLock()
  private var value: String? = "test-only"
  var isEmpty: Bool { lock.withLock { value == nil } }
  func credential(for publisherID: UUID) throws -> String? { lock.withLock { value } }
  func saveCredential(_ credential: String, for publisherID: UUID) throws { lock.withLock { value = credential } }
  func removeCredential(for publisherID: UUID) throws { try removeAllCredentials() }
  func removeAllCredentials() throws { lock.withLock { value = nil } }
}

private struct UnexpectedPublisherCollector: FinanceKitChangeCollecting {
  func collect(configuration: FinanceKitPublisherConfiguration, checkpoint: Data?,
               changedTypes: Set<FinanceKitBackgroundDataType>) async throws -> FinanceKitCollectedChanges {
    Issue.record("Renewal must replay the durable outbox without recollecting Wallet data")
    throw FinanceKitSyncError.invalidState
  }
}

private actor PublisherRotationBarrier {
  private var continuation: CheckedContinuation<Void, Never>?
  private var started: CheckedContinuation<Void, Never>?
  private(set) var calls = 0
  func wait() async {
    calls += 1
    await withCheckedContinuation {
      continuation = $0
      started?.resume()
      started = nil
    }
  }
  func waitUntilStarted() async {
    if continuation != nil { return }
    await withCheckedContinuation { started = $0 }
  }
  func resume() { continuation?.resume(); continuation = nil }
}

private actor PublisherDisconnectCalls {
  private(set) var targets: [FinanceKitDisconnectTarget] = []
  func record(_ target: FinanceKitDisconnectTarget) { targets.append(target) }
}

private struct UnavailablePublisherCollector: FinanceKitChangeCollecting {
  func collect(configuration: FinanceKitPublisherConfiguration, checkpoint: Data?,
               changedTypes: Set<FinanceKitBackgroundDataType>) async throws -> FinanceKitCollectedChanges {
    throw FinanceKitSyncError.invalidState
  }
}
