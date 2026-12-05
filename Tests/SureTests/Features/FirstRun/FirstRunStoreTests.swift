import Foundation
import Testing
@testable import Sure

@MainActor
@Suite("First-run steps and choices")
struct FirstRunStoreTests {
  @Test("First run opens on the intro and moves to the choices and back")
  func steps() {
    let store = makeStore()
    #expect(store.step == .intro)
    store.showChoices()
    #expect(store.step == .choosing)
    store.back()
    #expect(store.step == .intro)
    #expect(!store.isFinished)
  }

  @Test("Nothing can be chosen from the intro")
  func choosingNeedsTheChoicesStep() async {
    var completions = 0
    let store = makeStore(markCompleted: { completions += 1 })
    await store.choose(.demo)
    #expect(store.outcome == nil)
    #expect(completions == 0)
  }

  @Test("Wallet, a Sure server and the demo are offered in that order")
  func choiceOrder() {
    #expect(makeStore().choices.map(\.kind) == [.wallet, .server, .demo])
    #expect(makeStore(walletAvailable: false).choices.map(\.kind) == [.wallet, .server, .demo])
  }

  @Test("The server row follows the App Store offer as it loads")
  func serverOfferIsReadLive() throws {
    var offer = FirstRunServerOffer.unknown
    let store = makeStore(serverOffer: { offer })
    let before = try #require(store.choices.first { $0.kind == .server })
    offer = .subscription(monthlyPrice: "$0.99", trial: "1 week")
    let after = try #require(store.choices.first { $0.kind == .server })
    #expect(before.note != after.note)
    #expect(after.note == nil)
    #expect(after.badge.contains("1 week"))
  }

  @Test("Granting Wallet access finishes on the Wallet outcome; completion waits for setup")
  func walletGranted() async {
    var completions = 0
    let store = makeStore(connectWallet: { true }, markCompleted: { completions += 1 })
    store.showChoices()
    await store.choose(.wallet)
    #expect(store.outcome == .walletConnected)
    #expect(store.isFinished)
    #expect(completions == 0)
    store.close()
    store.close()
    #expect(completions == 1)
  }

  @Test("Declining Wallet access stays on the choices without finishing")
  func walletDeclined() async throws {
    var completions = 0
    let store = makeStore(connectWallet: { false }, markCompleted: { completions += 1 })
    store.showChoices()
    let before = try #require(store.choices.first)
    await store.choose(.wallet)
    #expect(store.phase == .idle)
    #expect(store.step == .choosing)
    #expect(store.walletDeclined)
    #expect(completions == 0)
    let after = try #require(store.choices.first)
    #expect(after.isEnabled)
    #expect(after.note != before.note)

    await store.choose(.demo)
    #expect(store.outcome == .exploreDemo)
  }

  @Test("A device without Wallet accounts cannot choose Wallet")
  func walletUnavailable() async throws {
    var requests = 0
    let store = makeStore(walletAvailable: false, connectWallet: { requests += 1; return true })
    store.showChoices()
    let wallet = try #require(store.choices.first)
    #expect(!wallet.isEnabled)
    await store.choose(.wallet)
    #expect(requests == 0)
    #expect(store.outcome == nil)
  }

  @Test("Wallet is requested once, and nothing else can be chosen while the system sheet is open")
  func walletRequestIsSingleFlight() async {
    var requests = 0
    var resume: CheckedContinuation<Bool, Never>?
    let store = makeStore(connectWallet: {
      requests += 1
      return await withCheckedContinuation { resume = $0 }
    })
    store.showChoices()
    let first = Task { await store.choose(.wallet) }
    while resume == nil { await Task.yield() }
    #expect(store.isBusy)
    await store.choose(.wallet)
    await store.choose(.demo)
    store.back()
    #expect(store.step == .choosing)
    #expect(store.outcome == nil)
    resume?.resume(returning: true)
    await first.value
    #expect(requests == 1)
    #expect(store.outcome == .walletConnected)
  }

  @Test("Choosing a Sure server finishes on the server outcome")
  func serverChosen() async {
    var completions = 0
    let store = makeStore(markCompleted: { completions += 1 })
    store.showChoices()
    await store.choose(.server)
    #expect(store.outcome == .connectServer)
    #expect(completions == 0)
    store.reopen()
    #expect(store.outcome == nil)
    #expect(store.step == .choosing)
    #expect(completions == 0)
  }

  @Test("Choosing the demo finishes on the demo outcome")
  func demoChosen() async {
    var completions = 0
    let store = makeStore(walletAvailable: false, markCompleted: { completions += 1 })
    store.showChoices()
    await store.choose(.demo)
    #expect(store.outcome == .exploreDemo)
    #expect(completions == 0)
  }

  @Test("A finished first run ignores further choices")
  func finishedIsFinal() async {
    var completions = 0
    let store = makeStore(markCompleted: { completions += 1 })
    store.showChoices()
    await store.choose(.demo)
    await store.choose(.server)
    store.back()
    #expect(store.outcome == .exploreDemo)
    #expect(store.step == .choosing)
    #expect(completions == 0)
  }

  @Test("Switching region replaces copy without leaving the current step")
  func applyRegion() {
    let store = makeStore()
    store.showChoices()
    store.apply(region: .unitedKingdom)
    #expect(store.configuration.region == .unitedKingdom)
    #expect(store.copy == FirstRunCopy.make(market: .market(for: .unitedKingdom)))
    #expect(store.step == .choosing)
  }

  @Test("Wallet held back cannot be chosen until it is revealed")
  func walletComingSoon() async {
    var requests = 0
    var opened = 0
    let store = FirstRunStore(
      configuration: FirstRunConfiguration(region: .unitedStates, currentMonth: "September", previousMonth: "August"),
      walletAvailable: true,
      walletComingSoon: true,
      openWalletEarly: { opened += 1 },
      serverOffer: { .unknown },
      connectWallet: { requests += 1; return true },
      markCompleted: {}
    )
    store.showChoices()
    let held = store.choices[0]
    #expect(held.kind == .wallet)
    #expect(!held.isEnabled)
    #expect(held.badge == "Soon")

    await store.choose(.wallet)
    #expect(requests == 0)
    #expect(!store.isFinished)

    store.revealWallet()
    store.revealWallet()
    #expect(opened == 1)
    #expect(store.choices[0].isEnabled)

    await store.choose(.wallet)
    #expect(requests == 1)
    #expect(store.outcome == .walletConnected)
  }

  private func makeStore(
    walletAvailable: Bool = true,
    serverOffer: @escaping () -> FirstRunServerOffer = { .unknown },
    connectWallet: @escaping () async -> Bool = { true },
    markCompleted: @escaping () -> Void = {}
  ) -> FirstRunStore {
    FirstRunStore(
      configuration: FirstRunConfiguration(region: .unitedStates, currentMonth: "September", previousMonth: "August"),
      walletAvailable: walletAvailable,
      serverOffer: serverOffer,
      connectWallet: connectWallet,
      markCompleted: markCompleted
    )
  }
}
