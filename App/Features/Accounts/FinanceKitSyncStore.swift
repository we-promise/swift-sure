import Foundation
import Observation
import SureKit

@MainActor @Observable
final class FinanceKitSyncStore {
  enum State: Equatable {
    case unavailable, idle, enrolling, active, syncing, importing, repairRequired, failed(String)
  }

  /// A healthy publisher can still have an unfinished upload.
  enum SyncResult: Equatable, Sendable { case completed, importing(PendingImport), busy, incomplete }

  /// The publisher drains its retained capture before collecting another one.
  @MainActor @Observable
  final class PendingImport: Equatable {
    let connectionID: UUID
    fileprivate(set) var completed = false

    init(connectionID: UUID) { self.connectionID = connectionID }
    nonisolated static func == (lhs: PendingImport, rhs: PendingImport) -> Bool { lhs === rhs }
  }

  /// A tab switch or a quick app re-entry must not re-enter the runner. The
  /// process lock would serialise anyway, but losing that race is not a failure
  /// worth showing anyone.
  static let foregroundSyncInterval: TimeInterval = 60

  private(set) var consentAcknowledged: Bool
  var showsConsentWithdrawalConfirmation = false
  private(set) var needsDisconnectRetry = false
  private let preferences: any FinanceKitSyncPreferences
  private(set) var state: State = .idle
  /// Why the last enrollment attempt stopped at the availability gate. Kept
  /// alongside `state` so the screen can explain an `.unavailable` result.
  private(set) var unavailableReason: DiagnosticWalletUnavailableReason?
  private(set) var batchValidationIssue: FinanceKitEventValidationIssue?
  private(set) var batchRejection: FinanceKitBatchRejection?
  var rejectionMessage: String? {
    guard let batchRejection else { return nil }
    let reason = batchRejection == .unknown ? "unrecognized protocol error" : batchRejection.rawValue
    if let issue = batchValidationIssue {
      let location = issue.eventIndex.map { "events[\($0)].\(issue.field.rawValue)" } ?? issue.field.rawValue
      let rule: String = switch issue.rule {
      case .requiredForBooked: "A booked transaction has no posting date. Sure requires posted_at."
      case .nonblank: "Sure requires nonblank text."
      case .textLimit(let limit): "Text exceeds Sure’s limit of \(limit) Unicode code points."
      case .supportedStatus: "The transaction status is not supported by Sure."
      case .notAfterCapture: "The timestamp is later than captured_at."
      case .uniqueIdentity: "This record identity appears more than once in the batch."
      case .readablePayload: "The saved batch could not be decoded for local inspection."
      }
      return "Sure rejected a Wallet batch (HTTP 422: \(reason)). Local check: \(location). \(rule) Uploads remain paused. Report this diagnostic before repairing again."
    }
    return "Sure rejected a Wallet batch (HTTP 422: \(reason)). Automatic retries are paused. Repair starts a new Wallet snapshot; if the error returns, report this code."
  }
  private(set) var health: FinanceKitConnectionRecord?
  private(set) var conflicts: [FinanceKitConflictRecord] = []
  private let serverURL: @MainActor () -> URL?
  private let accountsDidChange: @MainActor () async -> Void
  private let client: FinanceKitControlPlaneClient
  private let publisher: any FinanceKitPublisherLifecycleHandling
  private let diagnostics: (any DiagnosticsLogging)?
  private let syncTracking: FinanceKitSyncTracking
  private let entitlementExpiration: @Sendable () async -> Date?
  private let makeID: @Sendable () -> UUID
  private let runSync: @Sendable (Set<FinanceKitBackgroundDataType>) async throws -> FinanceKitSyncOutcome
  private let now: @Sendable () -> Date
  private var enrollment: Task<Void, Never>?
  private var changingSession = false
  private var pendingImport: PendingImport?
  private var pendingEnrollmentCleanup: UUID?
  private var localRepairRequired = false
  private var hasReportedPendingWithdrawal = false
  private var lastForegroundSyncAt: Date?
  private var isSyncing = false
  private var isUpdatingPublisher = false
  var isBusy: Bool { changingSession || enrollment != nil || isSyncing || isUpdatingPublisher }

  init(client: FinanceKitControlPlaneClient, publisher: any FinanceKitPublisherLifecycleHandling,
       preferences: any FinanceKitSyncPreferences,
       diagnostics: (any DiagnosticsLogging)? = nil,
       syncTracking: FinanceKitSyncTracking = .init(),
       serverURL: @escaping @MainActor () -> URL? = { nil },
       accountsDidChange: @escaping @MainActor () async -> Void = {},
       entitlementExpiration: @escaping @Sendable () async -> Date? = {
         await FinanceKitBackgroundEntitlementReader().expiration()
       },
       makeID: @escaping @Sendable () -> UUID = { UUID() },
       runSync: @escaping @Sendable (Set<FinanceKitBackgroundDataType>) async throws -> FinanceKitSyncOutcome = {
         try await FinanceKitSyncRunner().run(changedTypes: $0)
       },
       now: @escaping @Sendable () -> Date = { .now }) {
    self.serverURL = serverURL
    self.accountsDidChange = accountsDidChange
    self.preferences = preferences
    self.consentAcknowledged = preferences.consentAcknowledged ?? false
    self.needsDisconnectRetry = preferences.consentWithdrawalPending
    self.client = client; self.publisher = publisher; self.diagnostics = diagnostics
    self.syncTracking = syncTracking
    self.entitlementExpiration = entitlementExpiration; self.makeID = makeID
    self.runSync = runSync; self.now = now
  }

  func requestConsentChange(_ enabled: Bool) {
    guard !isBusy, !needsDisconnectRetry else { return }
    if enabled {
      consentAcknowledged = true
      preferences.consentAcknowledged = true
    } else if consentAcknowledged {
      showsConsentWithdrawalConfirmation = true
    }
  }

  func stopKeepingHistory() async {
    guard !isBusy else { return }
    showsConsentWithdrawalConfirmation = false
    isUpdatingPublisher = true
    defer { isUpdatingPublisher = false }
    do {
      // Revoke locally before persisting the off choice, including when offline.
      try publisher.blockBackgroundDelivery()
      consentAcknowledged = false
      preferences.consentAcknowledged = false
      needsDisconnectRetry = true
      preferences.consentWithdrawalPending = true
      try await publisher.stopKeepingHistory()
      needsDisconnectRetry = false
      preferences.consentWithdrawalPending = false
      clearStatus()
    } catch {
      reportFailure(.disconnect, error: error)
      if needsDisconnectRetry { hasReportedPendingWithdrawal = true }
      state = .failed(consentAcknowledged
        ? "Wallet sync couldn’t be stopped. Try again."
        : "Wallet uploads are stopped on this device. Sure hasn’t confirmed disconnection. Retry to finish; synchronized transactions will be kept.")
    }
  }

  func enroll(accounts: [LocalFinancialAccount]) async {
    guard !isBusy, consentAcknowledged, !needsDisconnectRetry, !Task.isCancelled else { return }
    let task = Task { await performEnrollment(accounts: accounts) }
    enrollment = task
    defer { enrollment = nil }
    await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
  }

  /// Enrollment uses the active credentials for each request. Stop it before
  /// the session can change, including a publisher install already in flight.
  func prepareForSessionChange() async {
    changingSession = true
    enrollment?.cancel()
    await enrollment?.value
  }

  func resumeSession() { changingSession = false }

  private func performEnrollment(accounts: [LocalFinancialAccount]) async {
    guard !Task.isCancelled else { return }
    state = .enrolling
    unavailableReason = nil
    let originalServer = serverURL()
    var createdConnectionID: UUID?
    do {
      // Durable configuration is authoritative, even before the first view refresh.
      if await publisher.configuredConnectionID() != nil {
        await refreshStatus()
        return
      }
      if let pendingEnrollmentCleanup {
        try await client.disconnect(connectionID: pendingEnrollmentCleanup, serverURL: originalServer)
        if let originalServer {
          try await publisher.setPendingDisconnection(
            .init(connectionID: pendingEnrollmentCleanup, serverURL: originalServer), pending: false)
        }
        self.pendingEnrollmentCleanup = nil
      }
      let moment = now()
      let consent = try FinanceKitUploadConsent(grantedAt: moment, selectedSourceAccountIDs: accounts.map(\.id),
        uploadAuthorized: true, familyVisibilityAcknowledged: true, remoteProcessingAcknowledged: true)
      let mappings = try accounts.map { account -> FinanceKitAccountMappingRequest in
        guard let balance = account.balance else { throw FinanceKitControlPlaneError.missingBalance }
        let decimal = balance.decimalValue
        let amount = NSDecimalNumber(decimal: decimal < 0 ? -decimal : decimal).stringValue
        return .init(sourceID: account.id,
          body: .init(name: account.name, institutionName: account.institutionName,
            currency: balance.currency.rawValue, accountableType: account.kind == .asset ? "Depository" : "CreditCard",
            subtype: account.kind == .asset ? "checking" : "credit_card", ledgerTimezone: TimeZone.autoupdatingCurrent.identifier,
            bookedBalance: .init(amount: amount, currency: balance.currency.rawValue,
              direction: decimal < 0 ? "debit" : "credit"), observedAt: moment))
      }
      guard await entitlementExpiration() != nil else {
        unavailableReason = .subscriptionMissing
        diagnostics?.log(.walletSyncUnavailable(reason: .subscriptionMissing))
        state = .unavailable
        return
      }
      guard try await client.capabilities().available else {
        unavailableReason = .capabilitiesUnavailable
        diagnostics?.log(.walletSyncUnavailable(reason: .capabilitiesUnavailable))
        state = .unavailable
        return
      }
      let connection = try await client.enroll(.init(enrollmentID: makeID(), consent: consent))
      createdConnectionID = connection.connectionID
      for mapping in mappings {
        _ = try await client.map(connectionID: connection.connectionID, account: mapping)
      }
      let activation = try await client.activate(connectionID: connection.connectionID)
      try Task.checkCancellation()
      try await publisher.install(configuration: activation.configuration(), credential: activation.publisherCredential)
      localRepairRequired = false
      await refreshStatus()
      await accountsDidChange()
    } catch {
      if let createdConnectionID {
        pendingEnrollmentCleanup = createdConnectionID
        do {
          // Finish rollback with the original credentials even if the enrollment
          // task was cancelled. Session replacement waits for this task too.
          try await Task { try await client.disconnect(connectionID: createdConnectionID, serverURL: originalServer) }.value
          pendingEnrollmentCleanup = nil
        } catch {
          reportFailure(.enrollmentCleanup, error: error)
          if let originalServer {
            let target = FinanceKitDisconnectTarget(connectionID: createdConnectionID, serverURL: originalServer)
            do { try await Task { try await publisher.setPendingDisconnection(target, pending: true) }.value }
            catch { reportFailure(.enrollmentCleanup, error: error) }
          }
          state = .failed("Wallet sync setup couldn’t be removed from Sure. Try again to finish cleanup.")
          return
        }
      }
      reportFailure(.enroll, error: error)
      state = .failed("Wallet sync couldn’t be enabled. Try again.")
    }
  }

  /// Collects everything since the checkpoint and uploads it. An empty hint set
  /// is the supported "collect everything" request, not a workaround.
  @discardableResult
  func sync() async -> SyncResult {
    guard !isBusy else { return .busy }
    guard consentAcknowledged, !needsDisconnectRetry, case .active = state,
          let connectionID = health?.connectionID else { return .incomplete }
    state = .syncing
    isSyncing = true
    defer { isSyncing = false }
    do {
      let outcome = try await syncTracking.record { try await syncWithCredentialRecovery() }
      switch outcome {
      case .repairRequired:
        localRepairRequired = true
        batchRejection = await publisher.batchRejection()
        batchValidationIssue = await publisher.batchValidationIssue()
        reportRepairRequired()
        state = .repairRequired
      case .notConfigured:
        clearStatus()
      case .uploaded, .noChanges:
        await refreshStatus()
        guard state == .active, health?.connectionID == connectionID else { return .incomplete }
        if pendingImport?.connectionID == connectionID {
          pendingImport?.completed = true
          pendingImport = nil
        }
        return .completed
      case .busy:
        state = .active
        return .busy
      }
    } catch let error as FinanceKitBatchUploadError where error.kind == .rejected {
      batchRejection = FinanceKitBatchRejection(serverCode: error.code)
      batchValidationIssue = await publisher.batchValidationIssue()
      localRepairRequired = true
      reportRepairRequired()
      state = .repairRequired
    } catch FinanceKitSyncError.importPending {
      guard health?.connectionID == connectionID else { return .incomplete }
      state = .importing
      if let pendingImport, pendingImport.connectionID == connectionID { return .importing(pendingImport) }
      let receipt = PendingImport(connectionID: connectionID)
      pendingImport = receipt
      return .importing(receipt)
    } catch FinanceKitSyncError.streamFailed {
      reportFailure(.sync, error: FinanceKitSyncError.streamFailed)
      await refreshStatus()
    } catch FinanceKitProcessLockError.busy {
      // Another pass already holds the outbox; its result arrives on the next refresh.
      await refreshStatus()
      return .busy
    } catch {
      reportFailure(.sync, error: error)
      state = .failed("Wallet sync couldn’t finish. Try again.")
    }
    return .incomplete
  }

  private func syncWithCredentialRecovery() async throws -> FinanceKitSyncOutcome {
    do {
      return try await runSync([])
    } catch let error as FinanceKitBatchUploadError where error == .publisherUnauthorized {
      try Task.checkCancellation()
      // Only the dedicated publisher credential is renewed; never refresh OAuth
      // or re-enroll. A second rejection escapes without another rotation loop.
      try await publisher.renewCredential()
      return try await runSync([])
    }
  }

  /// The scene-phase entry point: refreshes health, then syncs if this device is
  /// still a configured publisher and the last attempt is old enough.
  func syncOnForeground() async {
    guard !isBusy, !showsConsentWithdrawalConfirmation else { return }
    let moment = now()
    if let last = lastForegroundSyncAt, moment.timeIntervalSince(last) < Self.foregroundSyncInterval { return }
    lastForegroundSyncAt = moment
    await refresh()
    guard case .active = state else { return }
    await sync()
  }

  func refresh() async {
    guard !isBusy else { return }
    await refreshStatus()
  }

  private func refreshStatus() async {
    let pendingWithdrawal = await publisher.hasPendingConsentWithdrawal()
    if needsDisconnectRetry || pendingWithdrawal {
      if !hasReportedPendingWithdrawal {
        diagnostics?.log(.walletSyncFailed(operation: .disconnect, failure: .disconnectPending))
        hasReportedPendingWithdrawal = true
      }
      needsDisconnectRetry = true
      consentAcknowledged = false
      preferences.consentAcknowledged = false
      state = .failed("Wallet uploads are stopped on this device. Retry to finish disconnecting from Sure; synchronized transactions will be kept.")
      return
    }
    guard let connectionID = await publisher.configuredConnectionID() else {
      // With no configured connection there is nothing to refresh into, and a
      // terminal result the user has not acted on yet is the one thing worth
      // keeping on screen. Refreshing must not erase it.
      if case .failed = state { return }
      if case .unavailable = state { return }
      clearStatus()
      return
    }
    if preferences.consentAcknowledged == nil {
      consentAcknowledged = true
      preferences.consentAcknowledged = true
    }
    guard consentAcknowledged else { clearStatus(); return }
    guard !localRepairRequired, !(await publisher.requiresRepair()) else {
      let wasRepairRequired = state == .repairRequired
      if let rejection = await publisher.batchRejection() { batchRejection = rejection }
      batchValidationIssue = await publisher.batchValidationIssue()
      if !wasRepairRequired { reportRepairRequired() }
      state = .repairRequired
      return
    }
    do {
      let value = try await client.health(connectionID: connectionID)
      let conflicts = try await client.conflicts(connectionID: connectionID).conflicts
      guard value.connectionID == connectionID,
            await publisher.configuredConnectionID() == connectionID else { clearStatus(); return }
      if pendingImport?.connectionID != connectionID { pendingImport = nil }
      let importedAccounts = value.lastImportedAt != nil && value.lastImportedAt != health?.lastImportedAt
      health = value
      self.conflicts = conflicts
      if value.status == "repair_required" {
        if state != .repairRequired { reportRepairRequired() }
        state = .repairRequired
      } else {
        state = .active
      }
      if importedAccounts { await accountsDidChange() }
    } catch {
      reportFailure(.status, error: error)
      state = .failed("Wallet sync status is unavailable.")
    }
  }

  private func clearStatus() {
    pendingImport = nil
    health = nil
    unavailableReason = nil
    batchValidationIssue = nil
    batchRejection = nil
    conflicts = []
    localRepairRequired = false
    hasReportedPendingWithdrawal = false
    lastForegroundSyncAt = nil
    state = .idle
  }

  func resetForSessionChange() {
    changingSession = false
    preferences.consentAcknowledged = nil
    preferences.consentWithdrawalPending = false
    consentAcknowledged = false
    needsDisconnectRetry = false
    showsConsentWithdrawalConfirmation = false
    pendingEnrollmentCleanup = nil
    clearStatus()
  }

  func repair() async {
    guard !isBusy else { return }
    isUpdatingPublisher = true
    defer { isUpdatingPublisher = false }
    guard await publisher.configuredConnectionID() != nil else { clearStatus(); return }
    do {
      try await publisher.repair()
      pendingImport = nil
      batchValidationIssue = nil
      batchRejection = nil
      localRepairRequired = false
      await refreshStatus()
    } catch {
      reportFailure(.repair, error: error)
      state = .failed("Wallet sync repair failed.")
    }
  }

  func renew() async {
    guard !isBusy else { return }
    isUpdatingPublisher = true
    defer { isUpdatingPublisher = false }
    guard await publisher.configuredConnectionID() != nil else { clearStatus(); return }
    do {
      try await publisher.renewCredential()
      await refreshStatus()
    } catch {
      reportFailure(.renew, error: error)
      state = .failed("Wallet sync credential renewal failed.")
    }
  }

  func resolve(_ conflict: FinanceKitConflictRecord, keepingSure: Bool) async {
    guard !isBusy else { return }
    guard let connectionID = await publisher.configuredConnectionID() else { clearStatus(); return }
    do { _ = try await client.resolve(connectionID: connectionID, conflictID: conflict.id,
      resolution: keepingSure ? "keep_sure" : "retry_after_repair"); await refresh() }
    catch {
      reportFailure(.resolve, error: error)
      state = .failed("The conflict couldn’t be resolved.")
    }
  }

  private func reportRepairRequired() {
    guard !Task.isCancelled else { return }
    let issue = batchValidationIssue
    diagnostics?.log(.walletSyncFailed(
      operation: .sync, failure: batchRejection == nil ? .repairRequired : .rejected,
      rejection: batchRejection, field: issue?.field,
      rule: issue.map { DiagnosticWalletValidationRule($0.rule) }
    ))
  }

  private func reportFailure(_ operation: DiagnosticWalletOperation, error: Error) {
    guard !Task.isCancelled, DataFailure(error) != .cancelled else { return }
    diagnostics?.log(.walletSyncFailed(operation: operation, failure: DiagnosticWalletFailure(error)))
  }
}
enum FinanceKitControlPlaneError: Error { case missingBalance }

private extension DiagnosticWalletFailure {
  init(_ error: Error) {
    if let batch = error as? FinanceKitBatchUploadError {
      self = switch batch.kind {
      case .authentication: .authentication
      case .authorization: .authorization
      case .conflict: .conflict
      case .invalidResponse: .invalidResponse
      case .publisherRevoked: .publisherRevoked
      case .rateLimited: .rateLimited
      case .rejected: .rejected
      case .server: .server
      case .tooLarge: .tooLarge
      case .intercepted(.signInGateway): .signInGateway
      case .intercepted(.movedAddress): .movedAddress
      }
      return
    }
    if let sync = error as? FinanceKitSyncError {
      self = switch sync {
      case .eventTooLarge: .eventTooLarge
      case .historyTokenInvalid: .historyTokenInvalid
      case .importPending: .unknown
      case .invalidAmount: .invalidAmount
      case .invalidCheckpoint: .invalidCheckpoint
      case .invalidReceipt: .invalidReceipt
      case .invalidState: .invalidState
      case .sequenceExhausted: .sequenceExhausted
      case .streamFailed: .streamFailed
      case .unsupportedSourceValue: .unsupportedSourceValue
      }
      return
    }
    if error is FinanceKitControlPlaneError { self = .validation; return }
    self = switch DataFailure(error) {
    case .authentication: .authentication
    case .authorization: .authorization
    case .subscription: .subscription
    case .offline: .offline
    case .unavailable: .unavailable
    case .validation: .validation
    case .malformed: .malformed
    case .rateLimited: .rateLimited
    case .server: .server
    case .persistence: .persistence
    case .signInGateway: .signInGateway
    case .movedAddress: .movedAddress
    case .cancelled, .cleanup, .unknown: .unknown
    }
  }
}
