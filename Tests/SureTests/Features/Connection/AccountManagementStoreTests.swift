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

  @Test("A new session forgets what the last one was told")
  func sessionChangeForgets() async {
    let client = AccountManagementClientFake()
    client.ai = [.success(true)]
    client.delete = [.failure(SureAPIError.validation)]
    let store = makeStore(client)
    await store.enableAI()
    await store.deleteAccount()
    store.resetForSessionChange()
    #expect(store.ai == .unknown)
    #expect(store.deletion == .idle)
  }

  private func makeStore(
    _ client: AccountManagementClientFake,
    signOut: @escaping () async -> Void = {}
  ) -> AccountManagementStore {
    AccountManagementStore(client: client, signOut: signOut)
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
  var delete: [Result<Void, any Error>] = []
  var beforeAnswer: (() -> Void)?
  private(set) var calls: [String] = []

  func enableAI() async throws -> Bool {
    calls.append("enableAI")
    beforeAnswer?()
    return try ai.removeFirst().get()
  }

  func deleteAccount() async throws {
    calls.append("deleteAccount")
    beforeAnswer?()
    if !delete.isEmpty { try delete.removeFirst().get() }
  }
}
