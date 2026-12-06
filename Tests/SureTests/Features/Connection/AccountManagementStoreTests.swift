import Foundation
import Testing
@testable import Sure
import SureKit

@MainActor
@Suite("Account management store")
struct AccountManagementStoreTests {
  // MARK: AI

  @Test("AI shows what Sure answers, on or still off")
  func enableAI() async {
    let client = AccountManagementClientFake()
    client.ai = [.success(false), .success(true)]
    let store = makeStore(client)
    #expect(store.ai == .unknown)
    await store.enableAI()
    #expect(store.ai == .off)
    await store.enableAI()
    #expect(store.ai == .on)
    // Already on: nothing more is sent.
    await store.enableAI()
    #expect(client.calls == ["enableAI", "enableAI"])
  }

  @Test("AI is not shown as on before Sure answers")
  func enableAIWaitsForTheServer() async {
    let client = AccountManagementClientFake()
    client.ai = [.success(true)]
    let store = makeStore(client)
    client.beforeAnswer = { #expect(store.ai == .working) }
    await store.enableAI()
    #expect(store.ai == .on)
  }

  @Test("A failed AI request says why in plain words")
  func enableAIFailure() async {
    let client = AccountManagementClientFake()
    client.ai = [.failure(SureAPIError.forbidden), .failure(URLError(.notConnectedToInternet)),
                 .failure(CancellationError())]
    let store = makeStore(client)
    await store.enableAI()
    #expect(store.ai == .failed("This sign-in can’t turn AI on. It needs read and write access."))
    await store.enableAI()
    #expect(store.ai == .failed("Couldn’t reach Sure. Try again."))
    await store.enableAI()
    #expect(store.ai == .unknown)
  }

  // MARK: Reset

  @Test("A reset is watched until Sure says it is complete")
  func resetRunsToCompletion() async {
    let client = AccountManagementClientFake()
    client.statuses = [
      .success(AccountResetStatus(isComplete: false, remaining: 40)),
      .success(AccountResetStatus(isComplete: false, remaining: 10)),
      .success(AccountResetStatus(isComplete: true, remaining: 0))
    ]
    var waits: [Duration] = []
    var seen: [AccountManagementStore.ResetState] = []
    var progress: [Double?] = []
    var refreshes = 0
    var store: AccountManagementStore!
    store = makeStore(client, polling: AccountResetPolling(interval: .seconds(2), maxChecks: 10),
      wait: { waits.append($0); seen.append(store.reset); progress.append(store.resetProgress) },
      didReset: { refreshes += 1 })
    client.beforeAnswer = { if client.calls == ["startReset"] { #expect(store.reset == .starting) } }

    await store.resetData()

    #expect(store.reset == .finished)
    #expect(client.calls == ["startReset", "resetStatus", "resetStatus", "resetStatus"])
    #expect(waits == [.seconds(2), .seconds(2), .seconds(2)])
    #expect(seen == [.running(remaining: nil), .running(remaining: 40), .running(remaining: 10)])
    #expect(progress == [nil, 0, 0.75])
    #expect(refreshes == 1)
    #expect(!store.isBusy)
  }

  @Test("Nothing is shown as reset when Sure does not take it")
  func resetNotStarted() async {
    let client = AccountManagementClientFake()
    client.start = [.failure(SureAPIError.forbidden), .failure(SureAPIError.server(500))]
    var refreshes = 0
    let store = makeStore(client, didReset: { refreshes += 1 })
    await store.resetData()
    #expect(store.reset == .failed(
      "This sign-in can’t reset the account. It needs a household admin with read and write access."))
    await store.resetData()
    #expect(store.reset == .failed(DataFailure.server.localizedDescription))
    #expect(client.calls == ["startReset", "startReset"])
    #expect(refreshes == 0)
  }

  @Test("Watching a reset is bounded")
  func resetStopsAfterItsChecks() async {
    let client = AccountManagementClientFake()
    client.statuses = Array(repeating: .success(AccountResetStatus(isComplete: false, remaining: 7)), count: 3)
    var refreshes = 0
    let store = makeStore(client, polling: AccountResetPolling(interval: .seconds(1), maxChecks: 3),
      didReset: { refreshes += 1 })
    await store.resetData()
    #expect(store.reset == .unconfirmed(remaining: 7))
    #expect(client.calls.filter { $0 == "resetStatus" }.count == 3)
    // Sure took the reset, so what was downloaded is dropped all the same.
    #expect(refreshes == 1)
  }

  @Test("Watching can be stopped, and looked at again later")
  func resetCanStopBeingWatched() async {
    let client = AccountManagementClientFake()
    client.statuses = [
      .success(AccountResetStatus(isComplete: false, remaining: 12)),
      .success(AccountResetStatus(isComplete: false, remaining: 5)),
      .success(AccountResetStatus(isComplete: true, remaining: 0))
    ]
    var waitCount = 0
    var store: AccountManagementStore!
    store = makeStore(client, wait: { _ in
      waitCount += 1
      if waitCount == 2 {
        store.stopWatchingReset()
        try Task.checkCancellation()
      }
    })
    await store.resetData()
    #expect(store.reset == .unconfirmed(remaining: 12))
    #expect(client.calls == ["startReset", "resetStatus"])

    await store.checkReset()
    #expect(store.reset == .unconfirmed(remaining: 5))
    await store.checkReset()
    #expect(store.reset == .finished)
  }

  @Test("A status check that fails leaves the reset unconfirmed, not failed")
  func resetStatusFailure() async {
    let client = AccountManagementClientFake()
    client.statuses = [.failure(URLError(.timedOut)), .failure(URLError(.timedOut))]
    let store = makeStore(client)
    await store.resetData()
    #expect(store.reset == .unconfirmed(remaining: nil))
    await store.checkReset()
    #expect(store.reset == .unconfirmed(remaining: nil))
  }

  @Test("A new session drops a reset that was being watched")
  func sessionChangeDropsReset() async {
    let client = AccountManagementClientFake()
    client.statuses = [.success(AccountResetStatus(isComplete: false, remaining: 3))]
    var store: AccountManagementStore!
    var refreshes = 0
    store = makeStore(client, wait: { _ in store.resetForSessionChange() }, didReset: { refreshes += 1 })
    await store.resetData()
    #expect(store.reset == .idle)
    #expect(refreshes == 0)
  }

  // MARK: Delete

  @Test("Deleting signs out only after Sure confirms")
  func deleteThenSignOut() async {
    let client = AccountManagementClientFake()
    var events: [String] = []
    var store: AccountManagementStore!
    store = makeStore(client, signOut: { events.append("signOut") })
    client.beforeAnswer = {
      events.append("server")
      #expect(store.deletion == .working)
    }
    await store.deleteAccount()
    #expect(events == ["server", "signOut"])
    #expect(client.calls == ["deleteAccount"])
    #expect(store.deletion == .idle)
  }

  @Test("A deletion Sure does not confirm leaves the app signed in", arguments: [
    DeleteFailure(error: SureAPIError.validation, message: "Sure couldn’t delete this account. Nothing was changed."),
    DeleteFailure(error: SureAPIError.forbidden,
                  message: "This sign-in can’t delete the account. It needs read and write access."),
    DeleteFailure(error: SureAPIError.unauthorized,
                  message: "Sure didn’t accept this sign-in. Log out and sign in again."),
    DeleteFailure(error: SureAPIError.decoding, message: DataFailure.malformed.localizedDescription),
    DeleteFailure(error: SureAPIError.transport, message: "Couldn’t reach Sure. Try again."),
    DeleteFailure(error: BackendAccessError.subscriptionRequired,
                  message: "An active subscription is needed to change this Sure account.")
  ])
  func deleteFailure(_ failure: DeleteFailure) async {
    let client = AccountManagementClientFake()
    client.delete = [.failure(failure.error)]
    var signedOut = false
    let store = makeStore(client, signOut: { signedOut = true })
    await store.deleteAccount()
    #expect(store.deletion == .failed(failure.message))
    #expect(!signedOut)
  }

  @Test("Reset and delete never run at the same time")
  func oneDestructiveActionAtATime() async {
    let client = AccountManagementClientFake()
    client.statuses = [.success(AccountResetStatus(isComplete: true, remaining: 0))]
    var signedOut = false
    var store: AccountManagementStore!
    store = makeStore(client, wait: { _ in
      #expect(store.isBusy)
      await store.deleteAccount()
      await store.resetData()
    }, signOut: { signedOut = true })
    await store.resetData()
    #expect(client.calls == ["startReset", "resetStatus"])
    #expect(!signedOut)
  }

  @Test("Progress lines read plainly")
  func progressText() {
    #expect(AccountSettingsSection.runningText(nil) == "Sure is removing your data…")
    #expect(AccountSettingsSection.runningText(1) == "Sure is removing your data. 1 record left.")
    #expect(AccountSettingsSection.runningText(1_204) == "Sure is removing your data. \(1_204.formatted()) records left.")
    #expect(AccountSettingsSection.unconfirmedText(nil) == "Sure took the reset and may still be working on it.")
    #expect(AccountSettingsSection.unconfirmedText(3) == "Sure is still removing your data. 3 records left.")
  }

  private func makeStore(
    _ client: AccountManagementClientFake,
    polling: AccountResetPolling = AccountResetPolling(interval: .seconds(1), maxChecks: 5),
    wait: @escaping (Duration) async throws -> Void = { _ in },
    signOut: @escaping () async -> Void = {},
    didReset: @escaping () async -> Void = {}
  ) -> AccountManagementStore {
    AccountManagementStore(client: client, polling: polling, wait: wait, signOut: signOut, didReset: didReset)
  }
}

struct DeleteFailure: Sendable, CustomTestStringConvertible {
  var error: any Error
  var message: String
  var testDescription: String { message }
}

@MainActor
final class AccountManagementClientFake: AccountManagementClient {
  var ai: [Result<Bool, any Error>] = []
  var start: [Result<Void, any Error>] = []
  var statuses: [Result<AccountResetStatus, any Error>] = []
  var delete: [Result<Void, any Error>] = []
  var beforeAnswer: (() -> Void)?
  private(set) var calls: [String] = []

  func enableAI() async throws -> Bool {
    calls.append("enableAI")
    beforeAnswer?()
    return try ai.removeFirst().get()
  }

  func startReset() async throws {
    calls.append("startReset")
    beforeAnswer?()
    if !start.isEmpty { try start.removeFirst().get() }
  }

  func resetStatus() async throws -> AccountResetStatus {
    calls.append("resetStatus")
    beforeAnswer?()
    return try statuses.removeFirst().get()
  }

  func deleteAccount() async throws {
    calls.append("deleteAccount")
    beforeAnswer?()
    if !delete.isEmpty { try delete.removeFirst().get() }
  }
}
