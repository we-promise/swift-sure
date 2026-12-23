import Foundation
import Testing
@testable import Sure
import SureKit

@MainActor
@Suite("FinanceKit foreground sync")
struct FinanceKitSyncStoreTests {
  @Test("Public demo enrollment needs the review with or without paid access", arguments: [true, false])
  func demoEnrollment(_ subscribed: Bool) async throws {
    let server = SureDemoServer.baseURL
    let activation = String(decoding: try APIFixture.data(named: "financekit-activation"), as: UTF8.self)
      .replacingOccurrences(of: "https://sure.example", with: server.absoluteString)
    let stub = HTTPDataTransportStub([
      try .http(json: #"{"available":true}"#, url: server),
      try .http(fixture: "financekit-connection-health", status: 201, url: server),
      try .http(json: Self.mappingJSON, url: server), try .http(json: activation, url: server),
      try .http(fixture: "financekit-connection-health", url: server),
      try .http(json: #"{"conflicts":[]}"#, url: server)
    ])
    let context = try SureRequestContext(baseURL: server, authorization: nil, connectionID: "fixture")
    let gate = BackendAccessGate()
    if subscribed { gate.update(expiration: .distantFuture) }
    let client = FinanceKitControlPlaneClient(transport: SureAPITransport(session: SureSession(context: context),
      dataTransport: SubscriptionHTTPDataTransport(base: stub, gate: gate)))
    let publisher = FinanceKitPublisherStub(connectionID: nil)
    let model = FinanceKitSyncStore(client: client, publisher: publisher, preferences: TestSyncPreferences(true),
      previewAvailable: true, serverURL: { server }, sessionID: { "fixture" },
      walletPermission: { $0 == [Self.account.id] },
      entitlementExpiration: { Issue.record("Demo asked for a subscription"); return nil },
      runSync: { _ in .noChanges })
    let review = try #require(model.review(accounts: [Self.account]))
    #expect(review.destination.isPublicDemo)
    await model.enroll(accounts: [Self.account])
    await model.syncOnForeground()
    #expect(await stub.requests().isEmpty)
    #expect(model.approve(review, selected: [Self.account.id], accounts: [Self.account]))
    await model.enroll(accounts: [Self.account])
    #expect(model.state == .active)
    #expect(await publisher.sharingApproval()?.isForServer(server) == true)
    let sent = await stub.requests()
    #expect(sent.allSatisfy { SureDemoServer.allowsRequest(to: $0.url) })
    #expect(sent.map(\.httpMethod) == ["GET", "POST", "PUT", "POST", "GET", "GET"])
  }

  @Test("Withdrawing Wallet access after enrollment rolls back before mapping or activating")
  func withdrawalDuringDemoEnrollment() async throws {
    let server = SureDemoServer.baseURL
    let stub = HTTPDataTransportStub([
      try .http(json: #"{"available":true}"#, url: server),
      try .http(fixture: "financekit-connection-health", status: 201, url: server),
      try .http(status: 204, url: server)
    ])
    let publisher = FinanceKitPublisherStub(connectionID: nil)
    let model = FinanceKitSyncStore(
      client: FinanceKitControlPlaneClient(transport: Self.uploadTransport(stub, server: server)),
      publisher: publisher, preferences: TestSyncPreferences(true),
      previewAvailable: true, serverURL: { server }, sessionID: { "fixture" },
      walletPermission: { _ in await stub.requests().count < 2 }, entitlementExpiration: { nil })
    let review = try #require(model.review(accounts: [Self.account]))
    #expect(model.approve(review, selected: [Self.account.id], accounts: [Self.account]))
    await model.enroll(accounts: [Self.account])
    #expect(await stub.requests().map(\.httpMethod) == ["GET", "POST", "DELETE"])
    #expect(await publisher.configuredConnectionID() == nil)
    #expect(model.state != .active)
  }

  @Test("A Wallet review never follows a change of server, family or Apple grant",
    arguments: ["demo-private", "private-demo", "new-family", "revoked"])
  func walletReviewChanges(_ change: String) async throws {
    let other = URL(string: "https://sure.example")!
    var server = change == "private-demo" ? other : SureDemoServer.baseURL
    var owner = "fixture"
    let stub = HTTPDataTransportStub([])
    let model = FinanceKitSyncStore(
      client: FinanceKitControlPlaneClient(transport: Self.uploadTransport(stub, server: server)),
      publisher: FinanceKitPublisherStub(connectionID: nil), preferences: TestSyncPreferences(true),
      previewAvailable: true, serverURL: { server }, sessionID: { owner },
      walletPermission: { _ in change != "revoked" }, entitlementExpiration: { .distantFuture })
    let review = try #require(model.review(accounts: [Self.account]))
    #expect(model.approve(review, selected: [Self.account.id], accounts: [Self.account]))
    switch change {
    case "demo-private": server = other
    case "private-demo": server = SureDemoServer.baseURL
    case "new-family": owner = "another"
    default: break
    }
    if change != "revoked" {
      #expect(!model.approve(review, selected: [Self.account.id], accounts: [Self.account]))
    }
    await model.enroll(accounts: [Self.account])
    #expect(await stub.requests().isEmpty)
  }

  @Test("Outside preview the publisher stays paused and Stop uses only local state")
  func previewOnly() async throws {
    let transport = HTTPDataTransportStub([])
    let publisher = FinanceKitPublisherStub(connectionID: Self.connection)
    let model = FinanceKitSyncStore(client: FinanceKitControlPlaneClient(transport: Self.uploadTransport(transport)),
      publisher: publisher, preferences: TestSyncPreferences(), previewAvailable: false,
      serverURL: { URL(string: "https://sure.example") }, sessionID: { "fixture" },
      entitlementExpiration: { .distantFuture }, runSync: { _ in Issue.record("Unexpected upload"); return .noChanges })
    #expect(model.review(accounts: [Self.account]) == nil)
    await model.refresh()
    #expect(model.canStop)
    await model.syncOnForeground()
    await model.enroll(accounts: [Self.account])
    await model.renew()
    await model.repair()
    #expect(await publisher.renewals == 0)
    #expect(await publisher.repairs == 0)
    #expect(await transport.requests().isEmpty)
    await model.stopKeepingHistory()
    #expect(await publisher.configuredConnectionID() == nil)
    #expect(!model.canStop)
  }

  @Test("A prior switch or an Apple grant does not approve the current accounts")
  func reviewRequired() async throws {
    let transport = HTTPDataTransportStub([try .http(json: #"{"available":true}"#),
      try .http(fixture: "financekit-connection-health", status: 201), try .http(status: 422), try .http(status: 204)])
    let model = store(transport: transport, publisher: FinanceKitPublisherStub(connectionID: nil),
      preferences: TestSyncPreferences(true))
    await model.enroll(accounts: [Self.account])
    #expect(await transport.requests().isEmpty)
  }

  @Test("A failed local Stop keeps its control and never claims that uploads have stopped")
  func failedLocalStop() async {
    let publisher = FinanceKitPublisherStub(connectionID: Self.connection, failBlock: true)
    let model = store(transport: HTTPDataTransportStub([]), publisher: publisher, preferences: TestSyncPreferences())
    await model.restoreControls()
    #expect(model.canStop)
    await model.stopKeepingHistory()
    #expect(model.canStop)
    #expect(!model.needsDisconnectRetry)
    #expect(model.state == .failed("Wallet sync couldn’t be stopped. Try again."))
  }

  @Test("Only a reviewed subset goes into the consent and mappings")
  func subsetOnly() async throws {
    let other = LocalFinancialAccount(id: UUID(uuidString: "00000000-0000-4000-8000-000000000002")!,
      name: "Other", institutionName: "Wallet", kind: .asset, balance: Self.account.balance)
    let all = [other, Self.account]
    let transport = HTTPDataTransportStub([
      try .http(json: #"{"available":true}"#), try .http(fixture: "financekit-connection-health", status: 201),
      try .http(json: Self.mappingJSON), try .http(fixture: "financekit-activation")
    ] + Self.refreshResponses)
    let preferences = TestSyncPreferences(false)
    let model = store(transport: transport, publisher: FinanceKitPublisherStub(connectionID: nil), preferences: preferences)
    let review = try #require(model.review(accounts: all))
    #expect(model.review(accounts: [Self.account, Self.account]) == nil)
    #expect(!model.approve(review, selected: [], accounts: all))
    #expect(!model.approve(review, selected: [Self.connection], accounts: all))
    #expect(!model.approve(review, selected: [Self.account.id], accounts: [other]))
    #expect(preferences.consentAcknowledged == false)
    await model.enroll(accounts: all)
    #expect(await transport.requests().isEmpty)
    #expect(model.approve(review, selected: [Self.account.id], accounts: all))
    await model.enroll(accounts: all)
    await model.enroll(accounts: [other])
    #expect(await transport.requests().isEmpty)
    await model.enroll(accounts: [Self.account])
    let requests = await transport.requests()
    struct Enrollment: Decodable { let consent: FinanceKitUploadConsent }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .sureTimestamp
    let post = try #require(requests.first { $0.httpMethod == "POST" })
    let consent = try decoder.decode(Enrollment.self, from: #require(post.httpBody)).consent
    #expect(consent.selectedSourceAccountIDs == [Self.account.id])
    #expect(consent.familyVisibilityAcknowledged && consent.uploadAuthorized && consent.remoteProcessingAcknowledged)
    #expect(requests.filter { $0.httpMethod == "PUT" }.compactMap(\.url?.lastPathComponent)
      == [Self.account.id.uuidString.lowercased()])
    #expect(model.state == .active)
  }

  @Test("An activation for another destination or selection is rolled back", arguments: ["server", "selection", "connection"])
  func alteredActivation(_ change: String) async throws {
    let original = String(decoding: try APIFixture.data(named: "financekit-activation"), as: UTF8.self)
    let parameter: String = switch change {
    case "server": "sure.example"
    case "selection": Self.account.id.uuidString.lowercased()
    default: Self.connection.uuidString.lowercased()
    }
    let activation = original.replacingOccurrences(of: parameter, with: change == "server"
      ? "different.example" : "00000000-0000-4000-8000-000000000002")
    let transport = HTTPDataTransportStub([
      try .http(json: #"{"available":true}"#), try .http(fixture: "financekit-connection-health", status: 201),
      try .http(json: Self.mappingJSON), try .http(json: activation), try .http(status: 204)
    ])
    let publisher = FinanceKitPublisherStub(connectionID: nil)
    let model = store(transport: transport, publisher: publisher)
    approve(model)
    await model.enroll(accounts: [Self.account])
    #expect(await transport.requests().map(\.httpMethod) == ["GET", "POST", "PUT", "POST", "DELETE"])
    #expect(await publisher.configuredConnectionID() == nil)
  }

  @Test("Stop interrupts enrollment even during publisher installation")
  func stopDuringEnrollment() async throws {
    let gate = EnrollmentGate()
    let transport = HTTPDataTransportStub([
      try .http(json: #"{"available":true}"#), try .http(fixture: "financekit-connection-health", status: 201),
      try .http(json: Self.mappingJSON), try .http(fixture: "financekit-activation"), try .http(status: 204)
    ])
    let publisher = FinanceKitPublisherStub(connectionID: nil, beforeInstall: { _ = await gate.wait() })
    let model = store(transport: transport, publisher: publisher)
    approve(model)
    let enrolling = Task { await model.enroll(accounts: [Self.account]) }
    await gate.waitUntilStarted()
    model.requestStop()
    #expect(model.showsConsentWithdrawalConfirmation)
    Task { await gate.resume() }
    await model.stopKeepingHistory()
    await enrolling.value
    #expect(await publisher.configuredConnectionID() == nil)
    #expect(model.state == .idle && !model.canStop && model.approval == nil)
    #expect(await transport.requests().last?.httpMethod == "DELETE")
  }

  @Test("Late sync responses after Stop cannot renew, retry or change the screen",
    arguments: [FinanceKitBatchUploadError.publisherUnauthorized, .init(kind: .rejected, code: "invalid_payload")])
  func stopDuringSync(_ error: FinanceKitBatchUploadError) async {
    let gate = EnrollmentGate()
    let publisher = FinanceKitPublisherStub(connectionID: Self.connection)
    let transport = HTTPDataTransportStub(Self.refreshResponses)
    let model = FinanceKitSyncStore(client: FinanceKitControlPlaneClient(transport: Self.uploadTransport(transport)),
      publisher: publisher, preferences: TestSyncPreferences(true),
      previewAvailable: true, serverURL: { URL(string: "https://sure.example") }, sessionID: { "fixture" },
      walletPermission: { _ in true },
      runSync: { _ in
        if await publisher.renewals == 0 { _ = await gate.wait() }
        throw error
      })
    await model.refresh()
    let syncing = Task { await model.sync() }
    await gate.waitUntilStarted()
    await model.stopKeepingHistory()
    await gate.resume()
    #expect(await syncing.value == .incomplete)
    #expect(await publisher.renewals == 0)
    #expect(model.state == .idle && !model.canStop && model.approval == nil)
  }

  @Test("A newly imported Wallet snapshot refreshes the account list once")
  func importedAccountsRefresh() async {
    var refreshes = 0
    let transport = HTTPDataTransportStub(Self.refreshResponses + Self.refreshResponses)
    let store = FinanceKitSyncStore(client: FinanceKitControlPlaneClient(transport: SureAPITransport(
      baseURL: URL(string: "https://sure.example")!, dataTransport: transport,
      authorizer: UnauthenticatedRequestAuthorizer())), publisher: FinanceKitPublisherStub(connectionID: Self.connection),
      preferences: TestSyncPreferences(true),
      previewAvailable: true, serverURL: { URL(string: "https://sure.example") }, sessionID: { "fixture" },
      accountsDidChange: { refreshes += 1 }, walletPermission: { _ in true })
    await store.refresh()
    #expect(refreshes == 1)
    await store.refresh()
    #expect(refreshes == 1)
  }

  @Test("Consent survives recreation, and cancelling withdrawal leaves it on")
  func persistentConsent() async {
    let preferences = TestSyncPreferences()
    let publisher = FinanceKitPublisherStub(connectionID: nil)
    let transport = HTTPDataTransportStub([])
    let first = store(transport: transport, publisher: publisher, preferences: preferences)
    #expect(!first.consentAcknowledged)
    approve(first)
    let second = store(transport: transport, publisher: publisher, preferences: preferences)
    #expect(second.consentAcknowledged)
    second.requestStop()
    #expect(second.showsConsentWithdrawalConfirmation)
    #expect(preferences.consentAcknowledged == true)
    second.showsConsentWithdrawalConfirmation = false
    #expect(second.consentAcknowledged)
    #expect(await transport.requests().isEmpty)
    await second.stopKeepingHistory()
    #expect(preferences.consentAcknowledged == false)
    #expect(!store(transport: transport, publisher: publisher, preferences: preferences).consentAcknowledged)
  }

  @Test("Logout clears Wallet upload consent and in-memory state")
  func logoutResetsConsent() {
    let preferences = TestSyncPreferences(true)
    preferences.consentWithdrawalPending = true
    let model = store(transport: HTTPDataTransportStub([]),
      publisher: FinanceKitPublisherStub(connectionID: nil), preferences: preferences)
    model.showsConsentWithdrawalConfirmation = true

    model.resetForSessionChange()

    #expect(!model.consentAcknowledged)
    #expect(!model.needsDisconnectRetry)
    #expect(!model.showsConsentWithdrawalConfirmation)
    #expect(preferences.consentAcknowledged == nil)
    #expect(!preferences.consentWithdrawalPending)
    #expect(model.state == .idle)
  }

  @Test("A configured publisher alone never grants consent or overrides an explicit off choice")
  func doesNotInferConsent() async {
    let preferences = TestSyncPreferences()
    let publisher = FinanceKitPublisherStub(connectionID: Self.connection)
    let first = store(transport: HTTPDataTransportStub(Self.refreshResponses), publisher: publisher, preferences: preferences)
    await first.refresh()
    #expect(!first.consentAcknowledged)
    #expect(preferences.consentAcknowledged == nil)
    #expect(first.canStop)
    preferences.consentAcknowledged = false
    let second = store(transport: HTTPDataTransportStub(Self.refreshResponses), publisher: publisher, preferences: preferences)
    await second.refresh()
    #expect(!second.consentAcknowledged)
  }

  @Test("A publisher left by interrupted replacement cannot grant consent to the new session")
  func interruptedSessionChange() async throws {
    let domain = "wallet-replacement-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let original = UserDefaultsFinanceKitSyncPreferences(defaults: defaults) { "original" }
    original.consentAcknowledged = true
    let replacement = UserDefaultsFinanceKitSyncPreferences(defaults: defaults) { "replacement" }
    let publisher = FinanceKitPublisherStub(connectionID: Self.connection)
    let transport = HTTPDataTransportStub(Self.refreshResponses)
    let model = store(transport: transport, publisher: publisher, preferences: replacement)
    await model.refresh()
    #expect(!model.consentAcknowledged)
    #expect(await model.sync() == .incomplete)
    await model.enroll(accounts: [Self.account])
    #expect(await transport.requests().isEmpty)
  }

  @Test("Enrollment cannot bypass the persisted consent choice")
  func enrollmentRequiresConsent() async {
    let transport = HTTPDataTransportStub([])
    let model = store(transport: transport, publisher: FinanceKitPublisherStub(connectionID: nil), preferences: TestSyncPreferences(false))
    await model.enroll(accounts: [Self.account])
    #expect(await transport.requests().isEmpty)
    #expect(model.state == .idle)
  }

  @Test("Offline withdrawal stays off after relaunch and can finish disconnecting later")
  func offlineWithdrawal() async {
    let preferences = TestSyncPreferences(true)
    let publisher = FinanceKitPublisherStub(connectionID: Self.connection)
    await publisher.setDisconnectFailures(1)
    let transport = HTTPDataTransportStub([])
    let diagnostics = DiagnosticRecordSpy()
    let first = store(transport: transport, publisher: publisher, preferences: preferences,
      diagnostics: diagnostics)
    await first.stopKeepingHistory()
    #expect(diagnostics.records == [.walletSyncFailed(operation: .disconnect, failure: .offline)])
    #expect(!first.consentAcknowledged)
    #expect(first.needsDisconnectRetry)
    #expect(preferences.consentWithdrawalPending)
    let second = store(transport: transport, publisher: publisher, preferences: preferences,
      diagnostics: diagnostics)
    await second.refresh()
    await second.refresh()
    #expect(diagnostics.records == [
      .walletSyncFailed(operation: .disconnect, failure: .offline),
      .walletSyncFailed(operation: .disconnect, failure: .disconnectPending)
    ])
    #expect(second.needsDisconnectRetry)
    #expect(!second.consentAcknowledged)
    await second.stopKeepingHistory()
    #expect(!second.needsDisconnectRetry)
    #expect(!preferences.consentWithdrawalPending)
    #expect(second.state == .idle)
    #expect(await transport.requests().isEmpty)
  }

  @Test("Sync now collects everything since the checkpoint")
  func syncCollectsEverything() async throws {
    let recorder = SyncRecorder()
    let analytics = SyncTrackingSpy()
    let store = makeStore(responses: Self.refreshResponses + Self.refreshResponses,
      recorder: recorder, syncTracking: analytics.tracking)

    await store.refresh()
    #expect(await store.sync() == .completed)

    #expect(recorder.recordedCalls == [[]])
    #expect(store.state == .active)
    #expect(analytics.stages == [.started, .succeeded])
  }

  @Test("A capture Sure has accepted but not imported reads as importing, not as a failure")
  func pendingImportIsNotAFailure() async throws {
    let recorder = SyncRecorder(result: { throw FinanceKitSyncError.importPending })
    let diagnostics = DiagnosticRecordSpy()
    let analytics = SyncTrackingSpy()
    let store = makeStore(responses: Self.refreshResponses, recorder: recorder,
      diagnostics: diagnostics, syncTracking: analytics.tracking)

    await store.refresh()
    guard case .importing(let receipt) = await store.sync() else {
      Issue.record("Expected a pending import")
      return
    }
    #expect(!receipt.completed)

    #expect(store.state == .importing)
    #expect(diagnostics.records.isEmpty)
    #expect(analytics.stages == [.started])
  }

  @Test("Only a later successful sync for the same session completes the pending import",
    arguments: ["same", "background", "replacement", "repair"])
  func foregroundCompletesPendingImport(_ action: String) async {
    let attempts = PendingSyncAttempts()
    let transport = HTTPDataTransportStub(Array(repeating: Self.refreshResponses, count: 6).flatMap { $0 })
    let store = FinanceKitSyncStore(client: FinanceKitControlPlaneClient(transport: SureAPITransport(
      baseURL: URL(string: "https://sure.example")!, dataTransport: transport,
      authorizer: UnauthenticatedRequestAuthorizer())), publisher: FinanceKitPublisherStub(connectionID: Self.connection),
      preferences: TestSyncPreferences(true),
      previewAvailable: true, serverURL: { URL(string: "https://sure.example") }, sessionID: { "fixture" },
      walletPermission: { _ in true }, runSync: { _ in try await attempts.run(backgroundApplied: action == "background") })
    await store.refresh()
    guard case .importing(let receipt) = await store.sync() else {
      Issue.record("Expected a pending import")
      return
    }
    await store.refresh()
    #expect(!receipt.completed)
    let pending = FinanceKitSyncStore.SyncResult.importing(receipt)
    #expect(pending.forSetup(currentState: .active) == pending)
    #expect(pending.forSetup(currentState: .repairRequired) == .incomplete)
    #expect(!receipt.completed)
    if action == "replacement" {
      let lifecycle = ApplicationConnectionLifecycle()
      lifecycle.financeKitSync = store
      await lifecycle.prepareForConnectionChange()
      await lifecycle.didCommitConnectionChange()
    } else if action == "repair" {
      await store.repair()
    }
    await store.syncOnForeground()
    #expect(await attempts.count == (action == "replacement" ? 1 : 2))
    #expect(receipt.completed == (action == "same" || action == "background"))
  }

  @Test("Losing the process lock is not shown to the user as a failure")
  func lockContentionIsNotAFailure() async throws {
    let recorder = SyncRecorder(result: { throw FinanceKitProcessLockError.busy })
    let diagnostics = DiagnosticRecordSpy()
    let analytics = SyncTrackingSpy()
    let store = makeStore(responses: Self.refreshResponses + Self.refreshResponses,
      recorder: recorder, diagnostics: diagnostics, syncTracking: analytics.tracking)

    await store.refresh()
    #expect(await store.sync() == .busy)

    #expect(store.state == .active)
    #expect(diagnostics.records.isEmpty)
    #expect(analytics.stages == [.started])
  }

  @Test("A busy runner leaves the upload incomplete even with a healthy publisher")
  func busyRunner() async {
    let recorder = SyncRecorder(result: { .busy })
    let store = makeStore(responses: Self.refreshResponses, recorder: recorder)
    await store.refresh()
    #expect(await store.sync() == .busy)
    #expect(store.state == .active)
  }

  @Test("An unexpected failure is reported once the user can act on it")
  func unexpectedFailureIsReported() async throws {
    let recorder = SyncRecorder(result: { throw FinanceKitSyncError.invalidReceipt })
    let diagnostics = DiagnosticRecordSpy()
    let analytics = SyncTrackingSpy()
    let store = makeStore(responses: Self.refreshResponses, recorder: recorder,
      diagnostics: diagnostics, syncTracking: analytics.tracking)

    await store.refresh()
    await store.sync()

    #expect(store.state == .failed("Wallet sync couldn’t finish. Try again."))
    #expect(diagnostics.records == [.walletSyncFailed(operation: .sync, failure: .invalidReceipt)])
    #expect(analytics.stages == [.started, .failed])
  }

  @Test func cancelledSyncDoesNotEmitFailure() async {
    let analytics = SyncTrackingSpy()
    let store = makeStore(responses: Self.refreshResponses,
      recorder: SyncRecorder(result: { throw URLError(.cancelled) }),
      syncTracking: analytics.tracking)

    await store.refresh()
    await store.sync()

    #expect(analytics.stages == [.started])
  }

  @Test("Validation code stays visible through refresh and foreground without another upload")
  func validationFailureIsActionable() async {
    let recorder = SyncRecorder(result: { throw FinanceKitBatchUploadError(kind: .rejected, code: "invalid_timestamp") })
    let store = makeStore(responses: Self.refreshResponses, recorder: recorder)
    await store.refresh()
    await store.sync()
    await store.refresh()
    await store.syncOnForeground()
    #expect(store.state == .repairRequired)
    #expect(store.rejectionMessage?.contains("HTTP 422: invalid_timestamp") == true)
    #expect(recorder.recordedCalls.count == 1)
  }

  @Test("Unknown response text is never included in persisted or displayed diagnostics")
  func unknownValidationCode() async {
    let secret = "unexpected server text containing private data"
    let recorder = SyncRecorder(result: { throw FinanceKitBatchUploadError(kind: .rejected, code: secret) })
    let diagnostics = DiagnosticRecordSpy()
    let store = makeStore(responses: Self.refreshResponses, recorder: recorder, diagnostics: diagnostics)
    await store.refresh()
    await store.sync()
    #expect(store.batchRejection == .unknown)
    #expect(store.rejectionMessage?.contains(secret) == false)
    #expect(store.rejectionMessage?.contains("HTTP 422") == true)
    #expect(diagnostics.records == [.walletSyncFailed(
      operation: .sync, failure: .rejected, rejection: .unknown)])
    #expect(!diagnostics.records[0].attributes.values.contains(secret))
  }

  @Test("Opening an existing rejection explains the offending field without syncing")
  func existingRejectionExplainsField() async {
    let publisher = FinanceKitPublisherStub(connectionID: Self.connection, rejection: .invalidPayload)
    let transport = HTTPDataTransportStub(Self.refreshResponses)
    let diagnostics = DiagnosticRecordSpy()
    let store = store(transport: transport, publisher: publisher, diagnostics: diagnostics)
    await store.refresh()
    await store.refresh()
    #expect(store.rejectionMessage?.contains("events[0].transaction.posted_at") == true)
    #expect(store.rejectionMessage?.contains("A booked transaction has no posting date") == true)
    #expect(await transport.requests().isEmpty)
    #expect(diagnostics.records == [.walletSyncFailed(operation: .sync, failure: .rejected,
      rejection: .invalidPayload, field: .postedAt, rule: .requiredForBooked)])
    await store.repair()
    #expect(store.batchValidationIssue == nil)
    #expect(store.rejectionMessage == nil)
  }

  @Test("Relaunch restores the rejection; explicit repair clears it")
  func restoresValidationRejection() async {
    let publisher = FinanceKitPublisherStub(connectionID: Self.connection, rejection: .duplicateRecord)
    let transport = HTTPDataTransportStub(Self.refreshResponses)
    let store = store(transport: transport, publisher: publisher)
    await store.refresh()
    #expect(store.state == .repairRequired)
    #expect(store.rejectionMessage?.contains("duplicate_record") == true)
    #expect(await transport.requests().isEmpty)
    await store.repair()
    #expect(store.state == .active)
    #expect(store.rejectionMessage == nil)
    #expect(await publisher.repairs == 1)
  }

  @Test("Re-entering the foreground twice in a minute syncs once")
  func foregroundSyncIsDebounced() async throws {
    let recorder = SyncRecorder(result: { .noChanges })
    let analytics = SyncTrackingSpy()
    let clock = TestClock(Date(timeIntervalSince1970: 1_789_725_600))
    let store = makeStore(
      responses: Self.refreshResponses + Self.refreshResponses + Self.refreshResponses + Self.refreshResponses,
      recorder: recorder,
      now: { clock.now },
      syncTracking: analytics.tracking
    )

    await store.syncOnForeground()
    await store.syncOnForeground()
    #expect(recorder.recordedCalls.count == 1)
    #expect(analytics.stages == [.started, .succeeded])

    clock.advance(FinanceKitSyncStore.foregroundSyncInterval + 1)
    await store.syncOnForeground()
    #expect(recorder.recordedCalls.count == 2)
    #expect(analytics.stages == [.started, .succeeded, .started, .succeeded])
  }

  @Test("A device that is not a configured publisher never reaches the runner")
  func unconfiguredDeviceDoesNotSync() async throws {
    let recorder = SyncRecorder()
    let analytics = SyncTrackingSpy()
    let store = makeStore(responses: [], recorder: recorder, connectionID: nil, syncTracking: analytics.tracking)

    await store.syncOnForeground()

    #expect(recorder.recordedCalls.isEmpty)
    #expect(analytics.stages.isEmpty)
    #expect(store.state == .idle)
  }

  @Test("A relaunched app recovers its connection from durable publisher state")
  func refreshRecoversConnectionWithoutEnrolling() async throws {
    let store = makeStore(responses: Self.refreshResponses, recorder: SyncRecorder())

    await store.refresh()

    #expect(store.state == .active)
    #expect(store.health?.lastAcceptedAt == Date(timeIntervalSince1970: 1_789_725_601))
    #expect(store.health?.lastImportedAt == Date(timeIntervalSince1970: 1_789_725_604))
  }

  @Test("Local repair outcome survives a health refresh")
  func repairOutcomeIsVisible() async {
    let analytics = SyncTrackingSpy()
    let store = makeStore(responses: Self.refreshResponses, recorder: SyncRecorder(result: { .repairRequired }),
      syncTracking: analytics.tracking)
    await store.refresh()
    await store.sync()
    await store.refresh()
    #expect(store.state == .repairRequired)
    #expect(analytics.stages == [.started, .failed])
  }

  @Test("Missing configuration clears previously displayed health")
  func notConfiguredClearsHealth() async {
    let store = makeStore(responses: Self.refreshResponses, recorder: SyncRecorder(result: { .notConfigured }))
    await store.refresh()
    await store.sync()
    #expect(store.state == .idle)
    #expect(store.health == nil)
    #expect(store.conflicts.isEmpty)
  }

  @Test("Logout clears the connection for refresh, repair and renewal")
  func logoutClearsConnection() async throws {
    let publisher = FinanceKitPublisherStub(connectionID: Self.connection)
    let transport = HTTPDataTransportStub(Self.refreshResponses)
    let store = store(transport: transport, publisher: publisher)
    await store.refresh()
    try await publisher.disconnect()
    await store.refresh()
    await store.repair()
    await store.renew()
    #expect(store.state == .idle)
    #expect(store.health == nil)
    #expect(await transport.requests().count == 2)
  }

  @Test("Existing durable configuration prevents another enrollment before refresh")
  func configuredEnrollmentDoesNotCreateConnection() async {
    let transport = HTTPDataTransportStub(Self.refreshResponses)
    let store = store(transport: transport, publisher: FinanceKitPublisherStub(connectionID: Self.connection))
    approve(store)
    await store.enroll(accounts: [Self.account])
    #expect(store.state == .active)
    #expect(await transport.requests().allSatisfy { $0.httpMethod == "GET" })
  }

  @Test("All accounts are validated before any remote enrollment")
  func invalidAccountsDoNotEnroll() async {
    let transport = HTTPDataTransportStub([])
    let store = store(transport: transport, publisher: FinanceKitPublisherStub(connectionID: nil))
    var missingBalance = Self.account
    missingBalance.id = UUID(uuidString: "00000000-0000-4000-8000-000000000002")!
    missingBalance.balance = nil
    approve(store, accounts: [Self.account, missingBalance])
    await store.enroll(accounts: [Self.account, missingBalance])
    #expect(await transport.requests().isEmpty)
    #expect(store.state == .failed("Wallet sync couldn’t be enabled. Try again."))
  }

  @Test("Mapping, activation and installation failures remove the new remote connection", arguments: [0, 1, 2])
  func enrollmentRollback(stage: Int) async throws {
    var responses: [HTTPDataTransportStub.Result] = [
      try .http(json: #"{"available":true}"#), try .http(fixture: "financekit-connection-health", status: 201)
    ]
    if stage > 0 { responses.append(try .http(json: Self.mappingJSON)) }
    if stage > 1 { responses.append(try .http(fixture: "financekit-activation")) }
    else { responses.append(.failure(URLError(.notConnectedToInternet))) }
    responses.append(try .http(status: 204))
    let transport = HTTPDataTransportStub(responses)
    let publisher = FinanceKitPublisherStub(connectionID: nil, failInstall: stage == 2)
    let store = store(transport: transport, publisher: publisher)
    approve(store)
    await store.enroll(accounts: [Self.account])
    let requests = await transport.requests()
    #expect(requests.last?.httpMethod == "DELETE")
    #expect(requests.last?.url?.path == "/api/v1/financekit/connections/20000000-0000-4000-8000-000000000001")
    #expect(store.state == .failed("Wallet sync couldn’t be enabled. Try again."))
  }

  @Test("Enrollment preserves the Wallet balance direction for Sure's liability conversion", arguments: [Int64(-100), 100, 0])
  func successfulEnrollment(amount: Int64) async throws {
    let transport = HTTPDataTransportStub([
      try .http(json: #"{"available":true}"#), try .http(fixture: "financekit-connection-health", status: 201),
      try .http(json: Self.mappingJSON), try .http(fixture: "financekit-activation")
    ] + Self.refreshResponses)
    let publisher = FinanceKitPublisherStub(connectionID: nil)
    let store = store(transport: transport, publisher: publisher)
    var account = Self.account
    account.balance = Money(minorUnits: amount, currency: CurrencyCode("USD")!)
    approve(store)
    await store.enroll(accounts: [account])
    let request = try #require(await transport.requests().first { $0.httpMethod == "PUT" })
    let payload = try JSONDecoder().decode(EnrollmentBalanceProbe.self, from: #require(request.httpBody))
    #expect(payload.accountableType == "CreditCard")
    #expect(payload.bookedBalance.amount == (amount == 0 ? "0" : "1"))
    #expect(payload.bookedBalance.direction == (amount < 0 ? "debit" : "credit"))
    #expect(store.state == .active)
    #expect(await publisher.configuredConnectionID() == Self.connection)
    #expect(await transport.requests().map(\.httpMethod) == ["GET", "POST", "PUT", "POST", "GET", "GET"])
  }

  @Test("Failed rollback is retried before another enrollment")
  func failedRollbackPreventsDuplicate() async throws {
    let transport = HTTPDataTransportStub([
      try .http(json: #"{"available":true}"#), try .http(fixture: "financekit-connection-health", status: 201),
      .failure(URLError(.notConnectedToInternet)), .failure(URLError(.notConnectedToInternet)),
      .failure(URLError(.notConnectedToInternet))
    ])
    let publisher = FinanceKitPublisherStub(connectionID: nil)
    let store = store(transport: transport, publisher: publisher)
    approve(store)
    await store.enroll(accounts: [Self.account])
    await store.enroll(accounts: [Self.account])
    #expect(await transport.requests().map(\.httpMethod) == ["GET", "POST", "PUT", "DELETE", "DELETE"])
    store.resetForSessionChange()
    #expect(await publisher.pendingTarget == FinanceKitDisconnectTarget(
      connectionID: Self.connection, serverURL: URL(string: "https://sure.example")!))
  }

  @Test("Wallet setup cleanup and health failures report their own safe categories")
  func controlPlaneFailures() async throws {
    let diagnostics = DiagnosticRecordSpy()
    let transport = HTTPDataTransportStub([
      try .http(json: #"{"available":true}"#), try .http(fixture: "financekit-connection-health", status: 201),
      .failure(URLError(.notConnectedToInternet)), .failure(URLError(.notConnectedToInternet))
    ])
    let enrollment = store(transport: transport, publisher: FinanceKitPublisherStub(connectionID: nil),
      diagnostics: diagnostics)
    approve(enrollment)
    await enrollment.enroll(accounts: [Self.account])
    #expect(diagnostics.records == [.walletSyncFailed(operation: .enrollmentCleanup, failure: .offline)])

    let health = store(transport: HTTPDataTransportStub([.failure(URLError(.notConnectedToInternet))]),
      publisher: FinanceKitPublisherStub(connectionID: Self.connection), diagnostics: diagnostics)
    await health.refresh()
    #expect(diagnostics.records.last == .walletSyncFailed(operation: .status, failure: .offline))
  }

  @Test("A session change waits for cancellation cleanup on the original server")
  func sessionChangeWaitsForEnrollmentCleanup() async throws {
    let gate = EnrollmentGate()
    let transport = HTTPDataTransportStub([
      try .http(json: #"{"available":true}"#), try .http(fixture: "financekit-connection-health", status: 201),
      try .http(json: Self.mappingJSON), try .http(fixture: "financekit-activation"), try .http(status: 204)
    ])
    let publisher = FinanceKitPublisherStub(connectionID: nil, beforeInstall: { _ = await gate.wait() })
    let store = store(transport: transport, publisher: publisher)
    approve(store)
    let enrollment = Task { await store.enroll(accounts: [Self.account]) }
    await gate.waitUntilStarted()
    Task { await gate.resume() }
    await store.prepareForSessionChange()
    #expect(await transport.requests().map(\.httpMethod) == ["GET", "POST", "PUT", "POST", "DELETE"])
    #expect(await publisher.configuredConnectionID() == nil)
    await enrollment.value
  }

  @Test("Session changes cancel Wallet enrollment before it can send account details",
    arguments: ["replace", "logout", "cancel"])
  func changingSessionDuringEnrollment(_ action: String) async throws {
    let gate = EnrollmentGate()
    let transport = HTTPDataTransportStub([try .http(json: #"{"available":true}"#)])
    let store = FinanceKitSyncStore(
      client: FinanceKitControlPlaneClient(transport: Self.uploadTransport(transport)),
      publisher: FinanceKitPublisherStub(connectionID: nil), preferences: TestSyncPreferences(true),
      previewAvailable: true, serverURL: { URL(string: "https://sure.example") }, sessionID: { "fixture" },
      walletPermission: { _ in true },
      entitlementExpiration: { await gate.wait() })
    let lifecycle = ApplicationConnectionLifecycle()
    lifecycle.financeKitSync = store
    approve(store)
    let enrollment = Task { await store.enroll(accounts: [Self.account]) }
    await gate.waitUntilStarted()
    Task { await gate.resume() }
    if action == "logout" {
      await lifecycle.prepareForLogout()
      lifecycle.didLogOut()
    } else {
      await lifecycle.prepareForConnectionChange()
      #expect(store.isBusy)
      if action == "cancel" { await lifecycle.didConnect() }
      else { await lifecycle.didCommitConnectionChange() }
    }
    await enrollment.value
    #expect(await transport.requests().isEmpty)
    #expect(store.consentAcknowledged == (action == "cancel"))
    #expect(!store.isBusy)
  }

  @Test("Overlapping enrollment and refresh cannot start another connection")
  func duplicateEnrollmentIsRejected() async throws {
    let gate = EnrollmentGate()
    let transport = HTTPDataTransportStub([try .http(json: #"{"available":false}"#)])
    let store = FinanceKitSyncStore(
      client: FinanceKitControlPlaneClient(transport: Self.uploadTransport(transport)),
      publisher: FinanceKitPublisherStub(connectionID: nil), preferences: TestSyncPreferences(true),
      previewAvailable: true, serverURL: { URL(string: "https://sure.example") }, sessionID: { "fixture" },
      walletPermission: { _ in true }, entitlementExpiration: { await gate.wait() })
    approve(store)
    let first = Task { await store.enroll(accounts: [Self.account]) }
    await gate.waitUntilStarted()
    await store.refresh()
    await store.enroll(accounts: [Self.account])
    #expect(store.state == .enrolling)
    await gate.resume()
    await first.value
    #expect(await transport.requests().count == 1)
  }

  @Test("Publisher authorization recovers once and never loops", arguments: [false, true])
  func rejectedPublisherRecovery(alwaysReject: Bool) async throws {
    let attempts = PublisherSyncAttempts(alwaysReject: alwaysReject)
    let analytics = SyncTrackingSpy()
    let publisher = FinanceKitPublisherStub(connectionID: Self.connection)
    let transport = HTTPDataTransportStub(Self.refreshResponses + Self.refreshResponses)
    let store = FinanceKitSyncStore(client: FinanceKitControlPlaneClient(transport: SureAPITransport(
      baseURL: URL(string: "https://sure.example")!, dataTransport: transport,
      authorizer: UnauthenticatedRequestAuthorizer())), publisher: publisher, preferences: TestSyncPreferences(true),
      syncTracking: analytics.tracking,
      previewAvailable: true, serverURL: { URL(string: "https://sure.example") }, sessionID: { "fixture" },
      walletPermission: { _ in true },
      runSync: { _ in try await attempts.run() })
    await store.refresh()
    await store.sync()
    #expect(await attempts.count == 2)
    #expect(await publisher.renewals == 1)
    #expect(await transport.requests().allSatisfy { $0.httpMethod == "GET" })
    #expect(analytics.stages == [.started, alwaysReject ? .failed : .succeeded])
    if alwaysReject {
      #expect(store.state == .failed("Wallet sync couldn’t finish. Try again."))
    } else {
      #expect(store.state == .active)
    }
  }

  @Test("Other upload failures never rotate the publisher credential", arguments: [
    FinanceKitBatchUploadError.authentication, .authorization, .publisherRevoked, .server(503)
  ])
  func otherFailuresDoNotRenew(error: FinanceKitBatchUploadError) async {
    let publisher = FinanceKitPublisherStub(connectionID: Self.connection)
    let store = FinanceKitSyncStore(client: FinanceKitControlPlaneClient(transport: SureAPITransport(
      baseURL: URL(string: "https://sure.example")!, dataTransport: HTTPDataTransportStub(Self.refreshResponses),
      authorizer: UnauthenticatedRequestAuthorizer())), publisher: publisher, preferences: TestSyncPreferences(true),
      previewAvailable: true, serverURL: { URL(string: "https://sure.example") }, sessionID: { "fixture" },
      walletPermission: { _ in true }, runSync: { _ in throw error })
    await store.refresh()
    await store.sync()
    #expect(await publisher.renewals == 0)
  }

  @Test("Repeated renew, repair, refresh, and sync actions cannot overlap a renewal")
  func renewalRejectsOverlappingActions() async {
    let barrier = EnrollmentGate()
    let publisher = FinanceKitPublisherStub(connectionID: Self.connection, beforeRenew: { _ = await barrier.wait() })
    let transport = HTTPDataTransportStub(Self.refreshResponses + Self.refreshResponses)
    let store = store(transport: transport, publisher: publisher)
    await store.refresh()
    let renewal = Task { await store.renew() }
    await barrier.waitUntilStarted()
    #expect(store.isBusy)
    await store.renew()
    await store.repair()
    await store.refresh()
    await store.syncOnForeground()
    await store.sync()
    #expect(await publisher.renewals == 1)
    #expect(await publisher.repairs == 0)
    #expect(await transport.requests().count == 2)
    await barrier.resume()
    await renewal.value
    #expect(!store.isBusy)
    #expect(store.state == .active)
    #expect(await transport.requests().count == 4)
  }

  @Test("Renewal cannot be started while a foreground batch is uploading")
  func uploadingBlocksRenewal() async {
    let barrier = EnrollmentGate()
    let publisher = FinanceKitPublisherStub(connectionID: Self.connection)
    let store = FinanceKitSyncStore(client: FinanceKitControlPlaneClient(transport: SureAPITransport(
      baseURL: URL(string: "https://sure.example")!,
      dataTransport: HTTPDataTransportStub(Self.refreshResponses + Self.refreshResponses),
      authorizer: UnauthenticatedRequestAuthorizer())), publisher: publisher, preferences: TestSyncPreferences(true),
      previewAvailable: true, serverURL: { URL(string: "https://sure.example") }, sessionID: { "fixture" },
      walletPermission: { _ in true }, runSync: { _ in
        _ = await barrier.wait()
        return .uploaded(1)
      })
    await store.refresh()
    let upload = Task { await store.sync() }
    await barrier.waitUntilStarted()
    await store.renew()
    await store.repair()
    #expect(await publisher.renewals == 0)
    #expect(await publisher.repairs == 0)
    await barrier.resume()
    #expect(await upload.value == .completed)
    #expect(store.state == .active)
  }

  @Test("A missing subscription entitlement blocks enrollment before any request and survives refresh")
  func enrollmentRequiresSubscriptionEntitlement() async {
    let diagnostics = DiagnosticRecordSpy()
    let transport = HTTPDataTransportStub([])
    let model = FinanceKitSyncStore(client: FinanceKitControlPlaneClient(transport: SureAPITransport(
      baseURL: URL(string: "https://sure.example")!, dataTransport: transport,
      authorizer: UnauthenticatedRequestAuthorizer())), publisher: FinanceKitPublisherStub(connectionID: nil),
      preferences: TestSyncPreferences(true), diagnostics: diagnostics,
      previewAvailable: true, serverURL: { URL(string: "https://sure.example") }, sessionID: { "fixture" },
      walletPermission: { _ in true }, entitlementExpiration: { nil })
    approve(model)
    await model.enroll(accounts: [Self.account])
    #expect(await transport.requests().isEmpty)
    #expect(model.state == .unavailable)
    #expect(model.unavailableReason == .subscriptionMissing)
    #expect(diagnostics.records == [.walletSyncUnavailable(reason: .subscriptionMissing)])
    await model.refresh()
    #expect(model.state == .unavailable)
    #expect(model.unavailableReason == .subscriptionMissing)
  }

  @Test("A server without Wallet sync capability explains itself and is reported")
  func capabilitiesUnavailableIsExplained() async throws {
    let diagnostics = DiagnosticRecordSpy()
    let transport = HTTPDataTransportStub([try .http(json: #"{"available":false}"#)])
    let model = store(transport: transport, publisher: FinanceKitPublisherStub(connectionID: nil), diagnostics: diagnostics)
    approve(model)
    await model.enroll(accounts: [Self.account])
    #expect(model.state == .unavailable)
    #expect(model.unavailableReason == .capabilitiesUnavailable)
    #expect(diagnostics.records == [.walletSyncUnavailable(reason: .capabilitiesUnavailable)])
    #expect(await transport.requests().map(\.httpMethod) == ["GET"])
  }

  @Test("A failed enrollment stays visible through refreshes until the next attempt")
  func enrollmentFailureSurvivesRefresh() async {
    let transport = HTTPDataTransportStub([.failure(URLError(.notConnectedToInternet))])
    let model = store(transport: transport, publisher: FinanceKitPublisherStub(connectionID: nil))
    approve(model)
    await model.enroll(accounts: [Self.account])
    #expect(model.state == .failed("Wallet sync couldn’t be enabled. Try again."))
    await model.refresh()
    #expect(model.state == .failed("Wallet sync couldn’t be enabled. Try again."))
  }

  private static func uploadTransport(_ stub: HTTPDataTransportStub, server: URL = URL(string: "https://sure.example")!) -> SureAPITransport {
    let context = try! SureRequestContext(baseURL: server, authorization: nil, connectionID: "fixture")
    return SureAPITransport(session: SureSession(context: context), dataTransport: stub)
  }

  private nonisolated static let account = LocalFinancialAccount(
    id: UUID(uuidString: "00000000-0000-4000-8000-000000000001")!, name: "Wallet", institutionName: "Wallet",
    kind: .liability, balance: Money(minorUnits: 100, currency: CurrencyCode("USD")!))
  private static let mappingJSON = #"{"source_id":"00000000-0000-4000-8000-000000000001","lineage_id":"10000000-0000-4000-8000-000000000001","mapping_version":2,"account_id":"00000000-0000-4000-8000-000000000101"}"#

  private func approve(_ model: FinanceKitSyncStore, accounts: [LocalFinancialAccount] = [FinanceKitSyncStoreTests.account]) {
    guard let review = model.review(accounts: accounts) else { Issue.record("Missing review"); return }
    #expect(model.approve(review, selected: Set(accounts.map(\.id)), accounts: accounts))
  }

  private func store(transport: HTTPDataTransportStub, publisher: FinanceKitPublisherStub,
                     preferences: (any FinanceKitSyncPreferences)? = nil,
                     diagnostics: (any DiagnosticsLogging)? = nil) -> FinanceKitSyncStore {
    FinanceKitSyncStore(client: FinanceKitControlPlaneClient(transport: Self.uploadTransport(transport)),
      publisher: publisher, preferences: preferences ?? TestSyncPreferences(true), diagnostics: diagnostics,
      previewAvailable: true, serverURL: { URL(string: "https://sure.example") }, sessionID: { "fixture" },
      walletPermission: { _ in true },
      entitlementExpiration: { Date.distantFuture }, runSync: { _ in .noChanges })
  }

  private static var refreshResponses: [HTTPDataTransportStub.Result] {
    [
      try! .http(fixture: "financekit-connection-health"),
      try! .http(json: #"{"conflicts":[]}"#)
    ]
  }

  private nonisolated static let connection = UUID(uuidString: "20000000-0000-4000-8000-000000000001")!

  private func makeStore(
    responses: [HTTPDataTransportStub.Result],
    recorder: SyncRecorder,
    connectionID: UUID? = FinanceKitSyncStoreTests.connection,
    now: @escaping @Sendable () -> Date = { .now },
    diagnostics: (any DiagnosticsLogging)? = nil,
    syncTracking: FinanceKitSyncTracking = .init()
  ) -> FinanceKitSyncStore {
    let transport = SureAPITransport(
      baseURL: URL(string: "https://sure.example")!,
      dataTransport: HTTPDataTransportStub(responses),
      authorizer: UnauthenticatedRequestAuthorizer()
    )
    return FinanceKitSyncStore(
      client: FinanceKitControlPlaneClient(transport: transport),
      publisher: FinanceKitPublisherStub(connectionID: connectionID), preferences: TestSyncPreferences(true),
      diagnostics: diagnostics,
      syncTracking: syncTracking,
      previewAvailable: true, serverURL: { URL(string: "https://sure.example") }, sessionID: { "fixture" },
      walletPermission: { _ in true },
      runSync: { try recorder.run($0) },
      now: now
    )
  }
}

@MainActor
private final class SyncTrackingSpy {
  private(set) var stages: [FinanceKitSyncStage] = []
  var tracking: FinanceKitSyncTracking { FinanceKitSyncTracking { self.stages.append($0) } }
}

private actor FinanceKitPublisherStub: FinanceKitPublisherLifecycleHandling {
  private var connection: UUID?
  private var installedApproval: FinanceKitSharingApproval?
  private let failInstall: Bool
  private let failBlock: Bool
  private var rejection: FinanceKitBatchRejection?

  private let beforeRenew: @Sendable () async -> Void
  private let beforeInstall: @Sendable () async -> Void
  init(connectionID: UUID?, failInstall: Bool = false, failBlock: Bool = false, rejection: FinanceKitBatchRejection? = nil,
       beforeInstall: @escaping @Sendable () async -> Void = {}, beforeRenew: @escaping @Sendable () async -> Void = {}) {
    self.failBlock = failBlock
    self.beforeInstall = beforeInstall
    self.rejection = rejection
    connection = connectionID; self.failInstall = failInstall; self.beforeRenew = beforeRenew
  }

  func install(configuration: FinanceKitPublisherConfiguration, credential: String, approval: FinanceKitSharingApproval) async throws {
    await beforeInstall()
    try Task.checkCancellation()
    if failInstall { throw FinanceKitSyncError.invalidState }
    connection = configuration.connectionID
    installedApproval = approval
  }
  nonisolated func blockBackgroundDelivery() throws {
    if failBlock { throw FinanceKitSyncError.invalidState }
  }
  func configuredConnectionID() async -> UUID? { connection }
  func sharingApproval() async -> FinanceKitSharingApproval? {
    guard connection != nil else { return nil }
    if let installedApproval { return installedApproval }
    return try? .init(serverURL: URL(string: "https://sure.example")!,
      accountIDs: [UUID(uuidString: "00000000-0000-4000-8000-000000000001")!], grantedAt: testReadDate)
  }
  private(set) var renewals = 0
  private(set) var repairs = 0
  func renewCredential() async throws { renewals += 1; await beforeRenew() }
  func repair() async throws { repairs += 1; rejection = nil }
  func requiresRepair() async -> Bool { rejection != nil }
  func batchRejection() async -> FinanceKitBatchRejection? { rejection }
  func batchValidationIssue() async -> FinanceKitEventValidationIssue? {
    rejection == .invalidPayload ? .init(eventIndex: 0, field: .postedAt, rule: .requiredForBooked) : nil
  }
  func resumeIfConfigured() async { }
  func suspend() async { }
  private(set) var pendingTarget: FinanceKitDisconnectTarget?
  func setPendingDisconnection(_ target: FinanceKitDisconnectTarget, pending: Bool) async throws {
    pendingTarget = pending ? target : nil
  }
  private var disconnectFailures = 0
  func setDisconnectFailures(_ count: Int) { disconnectFailures = count }
  func disconnect() async throws {
    if disconnectFailures > 0 { disconnectFailures -= 1; throw URLError(.notConnectedToInternet) }
    connection = nil
  }
}

private final class SyncRecorder: @unchecked Sendable {
  private let lock = NSLock()
  private var calls: [Set<FinanceKitBackgroundDataType>] = []
  private let result: @Sendable () throws -> FinanceKitSyncOutcome

  init(result: @escaping @Sendable () throws -> FinanceKitSyncOutcome = { .uploaded(1) }) {
    self.result = result
  }

  var recordedCalls: [Set<FinanceKitBackgroundDataType>] { lock.withLock { calls } }

  func run(_ changedTypes: Set<FinanceKitBackgroundDataType>) throws -> FinanceKitSyncOutcome {
    lock.withLock { calls.append(changedTypes) }
    return try result()
  }
}

private final class TestClock: @unchecked Sendable {
  private let lock = NSLock()
  private var value: Date

  init(_ value: Date) { self.value = value }

  var now: Date { lock.withLock { value } }

  func advance(_ interval: TimeInterval) {
    lock.withLock { value = value.addingTimeInterval(interval) }
  }
}

private actor EnrollmentGate {
  private var continuation: CheckedContinuation<Date?, Never>?
  private var started: CheckedContinuation<Void, Never>?
  func wait() async -> Date? {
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
  func resume() { continuation?.resume(returning: .distantFuture); continuation = nil }
}

private actor PendingSyncAttempts {
  private(set) var count = 0
  func run(backgroundApplied: Bool) throws -> FinanceKitSyncOutcome {
    count += 1
    if count == 1 { throw FinanceKitSyncError.importPending }
    return backgroundApplied ? .noChanges : .uploaded(1)
  }
}

private actor PublisherSyncAttempts {
  private(set) var count = 0
  private var alwaysReject: Bool
  init(alwaysReject: Bool) { self.alwaysReject = alwaysReject }
  func run() throws -> FinanceKitSyncOutcome {
    count += 1
    if count == 1 || alwaysReject { throw FinanceKitBatchUploadError.publisherUnauthorized }
    return .uploaded(1)
  }
}

@MainActor
private final class TestSyncPreferences: FinanceKitSyncPreferences {
  var consentWithdrawalPending = false
  var consentAcknowledged: Bool?
  init(_ value: Bool? = nil) { consentAcknowledged = value }
}

private struct EnrollmentBalanceProbe: Decodable {
  var accountableType: String
  var bookedBalance: Balance
  struct Balance: Decodable { var amount: String; var direction: String }
  enum CodingKeys: String, CodingKey { case accountableType = "accountable_type", bookedBalance = "booked_balance" }
}
