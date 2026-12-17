import Testing
import SureKit
@testable import Sure

@MainActor
struct SetupStoreTests {
  @Test func aServerWithoutASubscriptionStartsAtThePaywallAndMovesOnWhenBought() {
    var hasAccess = false
    let store = makeStore(hasAccess: { hasAccess })
    #expect(store.step == .subscribe)
    store.accessChanged()
    #expect(store.step == .subscribe)
    hasAccess = true
    store.accessChanged()
    #expect(store.step == .server)
  }

  @Test func aSubscriberStartsAtTheServerAddress() {
    #expect(makeStore().step == .server)
  }

  @Test func theServerMustAnswerBeforeSignIn() async {
    var answers = false
    let sso = SSOProvider(rawValue: "authentik", label: "Sign in with Authentik", strategy: "openid_connect")
    let store = makeStore(serverProviders: { _ in answers ? [sso] : nil })
    await store.submitServer("https://sure.example")
    #expect(store.step == .server)
    #expect(store.serverProblem != nil)
    #expect(store.serverDetails == "details")
    store.serverAddressChanged()
    #expect(store.serverProblem == nil)
    #expect(store.serverDetails == nil)
    answers = true
    await store.submitServer("https://sure.example")
    #expect(store.step == .signIn)
    #expect(store.providers == [sso])
  }

  @Test func aSlowServerSaysToTryAgainAndShowsTheStatusOfAnError() async {
    var failure = ServerCheckFailure.timedOut
    let store = makeStore(checkServer: { _ in
      ServerCheck(providers: nil, report: ServerCheckReport(
        failure: failure, httpStatus: failure == .serverError ? 502 : nil, attempts: 2, duration: .seconds(60)))
    })
    await store.submitServer("https://sure.tail0000.ts.net")
    #expect(store.serverProblem == SetupStore.problem(.timedOut, httpStatus: nil))
    #expect(store.serverProblem?.contains("try again") == true)
    failure = .serverError
    await store.submitServer("https://sure.tail0000.ts.net")
    #expect(store.serverProblem?.contains("502") == true)
  }

  @Test func aSignInGatewayLinksToTheSetupGuide() async {
    var failure = ServerCheckFailure.signInGateway
    let store = makeStore(checkServer: { _ in
      ServerCheck(providers: nil, report: ServerCheckReport(failure: failure, attempts: 1, duration: .zero))
    })
    await store.submitServer("https://sure.example")
    #expect(store.serverProblem?.contains("sign-in gateway") == true)
    #expect(store.serverGuide == InterceptedAnswer.setupGuideURL)
    failure = .timedOut
    await store.submitServer("https://sure.example")
    #expect(store.serverGuide == nil)
  }

  @Test(arguments: [false, true]) func aCheckOvertakenByAnEditOrACloseIsDropped(closes: Bool) async {
    var recorded: [ServerCheckReport] = []
    var store: SetupStore!
    store = makeStore(checkServer: { _ in
      // The person edits the address, or closes setup, while the check runs.
      if closes { store.close() } else { store.serverAddressChanged() }
      return ServerCheck(providers: nil, report: ServerCheckReport(failure: .timedOut, attempts: 2, duration: .zero))
    }, recordServerCheck: { recorded.append($0) })
    await store.submitServer("https://sure.example")
    #expect(!store.isBusy)
    #expect(store.serverProblem == nil)
    #expect(store.serverDetails == nil)
    #expect(recorded.isEmpty)
  }

  @Test func aCurrentCheckIsRecordedOnce() async {
    var recorded: [ServerCheckReport] = []
    let store = makeStore(serverProviders: { _ in [] }, recordServerCheck: { recorded.append($0) })
    await store.submitServer("https://sure.example")
    #expect(recorded.count == 1)
  }

  /// Continue takes any address, so one without https:// hears what is missing.
  @Test func anAddressWithoutItsSchemeSaysWhatIsMissing() async {
    let store = makeStore(checkServer: { await ServerProbe(dataTransport: HTTPDataTransportStub([])).check($0) })
    await store.submitServer("sure.example.com")
    #expect(store.step == .server)
    #expect(store.serverProblem?.contains("https://") == true)
  }

  @Test func aCheckThatWasCancelledSaysNothing() async {
    let store = makeStore(checkServer: { _ in
      ServerCheck(providers: nil, report: ServerCheckReport(failure: .cancelled, attempts: 1, duration: .zero))
    })
    await store.submitServer("https://sure.example")
    #expect(store.step == .server)
    #expect(store.serverProblem == nil)
    #expect(store.serverDetails == nil)
  }

  @Test(arguments: ServerCheckFailure.allCases) func everyFailureHasWords(_ failure: ServerCheckFailure) {
    #expect(!SetupStore.problem(failure, httpStatus: 500).isEmpty)
  }

  @Test func aSecondFactorIsItsOwnStepAndCanBeLeft() async {
    let store = makeStore()
    await store.submitServer("https://sure.example")
    store.secondFactorRequired(true)
    #expect(store.step == .secondFactor)
    store.secondFactorRequired(false)
    #expect(store.step == .signIn)
  }

  @Test func aNewAccountIsItsOwnStepBehindSignIn() async {
    let store = makeStore()
    store.showSignUp()
    #expect(store.step == .server)
    await store.submitServer("https://sure.example")
    store.showSignUp()
    #expect(store.step == .signUp)
    #expect(store.canGoBack)
    store.back()
    #expect(store.step == .signIn)
    store.showSignUp()
    store.signedIn()
    #expect(store.step == .wallet)
  }

  @Test func losingTheSubscriptionPartWayComesBackToThePaywall() async {
    var hasAccess = true
    var signedIn = false
    let store = makeStore(hasAccess: { hasAccess }, isSignedIn: { signedIn })
    await store.submitServer("https://sure.example")
    signedIn = true
    store.signedIn()
    store.skipWallet()
    store.skipNotifications()
    await settle(store)
    hasAccess = false
    store.accessChanged()
    #expect(store.step == .subscribe)
    hasAccess = true
    store.accessChanged()
    #expect(store.step == .importing)
  }

  @Test func aFailedImportOffersSigningInAgainAndSaysWhy() async {
    let store = makeStore(counts: {
      .init(failed: [.accounts, .transactions, .budgets], problem: "An active subscription is required.")
    })
    await store.submitServer("https://sure.example")
    store.signedIn()
    store.skipWallet()
    store.skipNotifications()
    await settle(store)
    #expect(store.importFailed)
    #expect(store.importProblem == "An active subscription is required.")
    store.signInAgain()
    #expect(store.step == .server)
  }

  @Test func backStopsAtTheStepSetupOpenedOn() async {
    let store = makeStore()
    #expect(!store.canGoBack)
    await store.submitServer("https://sure.example")
    #expect(store.canGoBack)
    store.back()
    #expect(store.step == .server)
    #expect(!store.canGoBack)
  }

  @Test func thereIsNoWayBackToThePaywallOnceBought() {
    var hasAccess = false
    let store = makeStore(hasAccess: { hasAccess })
    hasAccess = true
    store.accessChanged()
    #expect(store.step == .server)
    #expect(!store.canGoBack)
  }

  @Test func signingInLeadsToWalletThenAlertsThenTheImport() async {
    var imported: [Bool] = []
    let store = makeStore(runImport: { _, wallet in imported.append(wallet) })
    await store.submitServer("https://sure.example")
    store.signedIn()
    #expect(store.step == .wallet)
    #expect(!store.canGoBack)
    await store.allowWallet()
    #expect(store.step == .walletCheck)
    #expect(store.walletAccounts == ["Apple Card"])
    store.confirmWallet()
    #expect(store.step == .notifications)
    await store.allowNotifications()
    #expect(store.step == .importing)
    await settle(store)
    #expect(imported == [true])
    #expect(store.items.map(\.kind) == [.accounts, .transactions, .budgets, .wallet])
    #expect(store.items.isFinished)
  }

  @Test func skippingWalletLeavesItOutOfTheImport() async {
    var imported: [Bool] = []
    let store = makeStore(runImport: { _, wallet in imported.append(wallet) })
    await store.submitServer("https://sure.example")
    store.signedIn()
    store.skipWallet()
    store.skipNotifications()
    await settle(store)
    #expect(imported == [false])
    #expect(store.items.map(\.kind) == [.accounts, .transactions, .budgets])
  }

  @Test func aDeclinedWalletSheetIsReportedAndCanBeRetriedOrLeft() async {
    let store = makeStore(connectWallet: { false })
    await store.submitServer("https://sure.example")
    store.signedIn()
    await store.allowWallet()
    #expect(store.step == .walletCheck)
    #expect(store.walletAccounts.isEmpty)
    store.retryWallet()
    #expect(store.step == .wallet)
    await store.allowWallet()
    store.confirmWallet()
    #expect(store.step == .notifications)
    #expect(!store.includesWallet)
  }

  @Test func walletTurnedOffInSettingsKeepsTheStepUpToSaySo() async {
    var access = SetupStore.WalletAccess.off
    let store = makeStore(connectWallet: { access == .allowed }, walletAccess: { access })
    await store.submitServer("https://sure.example")
    store.signedIn()
    await store.allowWallet()
    #expect(store.step == .wallet)
    #expect(store.walletAccess == .off)
    access = .allowed
    await store.allowWallet()
    #expect(store.step == .walletCheck)
    #expect(store.includesWallet)
  }

  @Test func theWalletStepIsSkippedWhereWalletCannotBeAsked() async {
    let store = makeStore(walletCanBeAsked: { false })
    await store.submitServer("https://sure.example")
    store.signedIn()
    #expect(store.step == .notifications)
  }

  @Test func someoneAlreadySignedInStartsAtWallet() {
    #expect(makeStore(isSignedIn: { true }).step == .wallet)
  }

  @Test func theDemoWaitsForContinueThenImportsWithoutWallet() async {
    var signInCount = 0
    var imported = false
    let store = makeStore(path: .demo, hasAccess: { false }, signInToDemo: {
      signInCount += 1
      return true
    }, runImport: { path, includesWallet in
      #expect(path == .demo)
      #expect(!includesWallet)
      imported = true
    })
    #expect(store.step == .demoSignIn)
    #expect(store.importPhase == .idle)
    #expect(signInCount == 0)
    store.continueToDemo()
    store.continueToDemo()
    await settle(store)
    #expect(store.step == .importing)
    #expect(signInCount == 1)
    #expect(imported)
    #expect(store.importPhase == .finished)
    #expect(!store.importFailed)
  }

  @Test func aDemoThatDoesNotAnswerCanBeTriedAgain() async {
    var works = false
    let store = makeStore(path: .demo, signInToDemo: { works })
    store.continueToDemo()
    await settle(store)
    #expect(store.importFailed)
    works = true
    store.retryImport()
    await settle(store)
    #expect(!store.importFailed)
  }

  @Test func walletOnlyImportsOnlyWallet() async {
    let store = makeStore(path: .wallet)
    await settle(store)
    #expect(store.items == [SetupImportItem(kind: .wallet, state: .done(count: 2))])
  }

  @Test func whatFailedToLoadSaysSoAndTheRestStillCounts() async {
    let store = makeStore(path: .demo, counts: {
      .init(accounts: 4, transactions: 0, budgets: 9, wallet: 0, failed: [.transactions])
    })
    store.continueToDemo()
    await settle(store)
    #expect(store.items.map(\.state) == [.done(count: 4), .failed, .done(count: 9)])
    #expect(!store.importFailed)
  }

  private func settle(_ store: SetupStore) async {
    for _ in 0..<200 where store.importPhase == .running { await Task.yield() }
  }

  private func makeStore(
    path: SetupStore.Path = .server,
    hasAccess: @escaping () -> Bool = { true },
    isSignedIn: @escaping () -> Bool = { false },
    serverProviders: @escaping (String) async -> [SSOProvider]? = { _ in [] },
    checkServer: ((String) async -> ServerCheck)? = nil,
    recordServerCheck: @escaping (ServerCheckReport) -> Void = { _ in },
    walletCanBeAsked: @escaping () -> Bool = { true },
    connectWallet: @escaping () async -> Bool = { true },
    walletAccess: @escaping () -> SetupStore.WalletAccess = { .notAsked },
    signInToDemo: @escaping () async -> Bool = { true },
    runImport: @escaping (SetupStore.Path, Bool) async -> Void = { _, _ in },
    counts: @escaping () -> SetupStore.Counts = { .init(accounts: 4, transactions: 86, budgets: 9, wallet: 2) }
  ) -> SetupStore {
    SetupStore(path: path, environment: .init(
      hasAccess: hasAccess, isSignedIn: isSignedIn,
      checkServer: checkServer ?? { address in
        let providers = await serverProviders(address)
        return ServerCheck(providers: providers, report: ServerCheckReport(
          failure: providers == nil ? .unknown : nil, attempts: 1, duration: .zero))
      },
      recordServerCheck: recordServerCheck,
      troubleshootingDetails: { "details" },
      walletCanBeAsked: walletCanBeAsked, walletAccess: walletAccess, walletAccounts: { ["Apple Card"] }, connectWallet: connectWallet,
      allowNotifications: { true }, signInToDemo: signInToDemo, runImport: runImport, counts: counts
    ))
  }
}
