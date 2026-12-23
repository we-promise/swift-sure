import Foundation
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

  @Test func backTransitionsReverseOnlyOnTheReturnTrip() async {
    let store = makeStore()
    await store.submitServer("https://sure.example")
    #expect(!store.goingBack)
    store.showSignUp()
    #expect(!store.goingBack)
    store.back()
    #expect(store.goingBack)
    store.back()
    #expect(store.goingBack)
    await store.submitServer("https://sure.example")
    #expect(!store.goingBack)
    store.secondFactorRequired(true)
    #expect(!store.goingBack)
    store.secondFactorRequired(false)
    #expect(store.goingBack)
  }

  @Test func aSubscriberStartsAtTheServerAddress() {
    #expect(makeStore().step == .server)
  }

  @Test func restoringAPreviousSessionCannotSkipServerEntry() async {
    let store = makeStore()
    await store.submitServer("https://sure.example")
    store.back()
    store.signedIn()
    #expect(store.step == .server)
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

  /// The underlying probe still rejects an unnormalized address.
  @Test func aRawAddressCannotBypassTheProbe() async {
    let store = makeStore(checkServer: { await ServerProbe(dataTransport: HTTPDataTransportStub([])).check($0) })
    await store.submitServer("sure.example.com")
    #expect(store.step == .server)
    #expect(store.serverProblem != nil)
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

  @Test("Prior Apple access still requires an explicit upload decision")
  func priorWalletAccess() async {
    var imported: [Bool] = []
    let store = makeStore(isSignedIn: { true }, walletAccess: { .allowed },
      runImport: { _, wallet in imported.append(wallet) })
    await store.allowWallet()
    #expect(!store.includesWallet)
    #expect(store.step == .walletCheck)
    #expect(store.walletReview?.accounts.map(\.id) == [testReadAccount.id])
    store.shareWallet([])
    #expect(store.step == .walletCheck)
    store.skipWalletSharing()
    #expect(store.walletReview == nil && store.walletAccounts.isEmpty)
    store.skipNotifications()
    await settle(store)
    #expect(imported == [false])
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
    #expect(!store.includesWallet)
    store.shareWallet([testReadAccount.id])
    #expect(store.walletAccounts == ["Apple Card"])
    #expect(store.step == .notifications)
    await store.allowNotifications()
    #expect(store.step == .importing)
    await settle(store)
    #expect(imported == [true])
    #expect(store.items.last?.note == "Apple Card")
    #expect(store.items.map(\.kind) == [.accounts, .transactions, .budgets, .wallet])
    #expect(store.items.isFinished)
  }

  @Test func retryOnlyUploadsWalletAndWaitsForTheResult() async {
    var imports = 0
    var retries = 0
    var canRetry = false
    let store = makeStore(isSignedIn: { true }, runImport: { _, _ in imports += 1 }, counts: {
      .init(accounts: 2, transactions: 3, budgets: 1, wallet: 1,
        failed: retries < 2 ? [.wallet] : [], canRetryWallet: canRetry)
    }, retryWalletSync: { retries += 1 })
    await store.allowWallet()
    store.shareWallet([testReadAccount.id])
    store.skipNotifications()
    #expect(store.items.last?.state == .working)
    await settle(store)
    #expect(!store.canRetryWalletSync)
    store.retryWalletSync()
    #expect(!store.isRetryingWallet)
    canRetry = true
    for attempt in 1...2 {
      #expect(store.canRetryWalletSync)
      store.retryWalletSync()
      store.retryWalletSync()
      #expect(!store.canRetryWalletSync)
      #expect(store.items.last?.state == .working)
      #expect(store.items.first?.state == .done(count: 2))
      for _ in 0..<200 where store.isRetryingWallet { await Task.yield() }
      #expect(retries == attempt)
      #expect(store.items.last?.state == (attempt == 1 ? .failed : .done(count: 1)))
    }
    #expect(!store.canRetryWalletSync)
    #expect(imports == 1)
  }

  @Test func walletSelectionUsesCurrentBalancesOnlyForConsentedAccounts() {
    let card = LocalFinancialAccount(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
      name: "Card", institutionName: "Bank", kind: .liability, balance: nil)
    var updated = card
    updated.balance = Money(minorUnits: 100, currency: CurrencyCode("USD")!)
    var other = card
    other.id = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    let selection = SetupWalletSelection(accounts: [card], connectionID: "original")
    #expect(selection.accounts(in: [other, updated], connectionID: "original") == [updated])
    #expect(selection.accounts(in: [other], connectionID: "original") == nil)
    #expect(selection.accounts(in: [updated], connectionID: "replacement") == nil)
  }

  @Test(arguments: [true, false])
  func pendingWalletRetryKeepsTheImportedAccounts(busy: Bool) async {
    var retried = false
    let store = makeStore(isSignedIn: { true }, counts: {
      if !retried { return .init(accounts: 2, failed: [.wallet], canRetryWallet: true) }
      return .init(accounts: 0, failed: [.accounts], notes: [.wallet: "Waiting"],
        canRetryWallet: busy, walletPending: true)
    }, retryWalletSync: { retried = true })
    await store.allowWallet()
    store.shareWallet([testReadAccount.id])
    store.skipNotifications()
    await settle(store)
    store.retryWalletSync()
    for _ in 0..<200 where store.isRetryingWallet { await Task.yield() }
    #expect(store.items.first?.state == .done(count: 2))
    #expect(store.items.first?.note != nil)
    #expect(store.items.last?.state == .pending)
    #expect(!store.items.isFinished)
    #expect(store.items.fractionSettled == 0.75)
    #expect(store.items.last?.note == "Waiting")
    #expect(!store.importFailed)
    #expect(store.canRetryWalletSync == busy)
  }

  @Test func failedAccountRefreshAfterWalletSuccessKeepsTheImportedCount() async {
    var retried = false
    let store = makeStore(isSignedIn: { true }, counts: {
      if retried { return .init(accounts: 0, wallet: 1, failed: [.accounts]) }
      return .init(accounts: 3, failed: [.wallet], canRetryWallet: true)
    }, retryWalletSync: { retried = true })
    await store.allowWallet()
    store.shareWallet([testReadAccount.id])
    store.skipNotifications()
    await settle(store)
    store.retryWalletSync()
    for _ in 0..<200 where store.isRetryingWallet { await Task.yield() }
    #expect(store.items.first?.state == .done(count: 3))
    #expect(store.items.first?.note != nil)
    #expect(store.items.last?.state == .done(count: 1))
    #expect(!store.canRetryWalletSync)
  }

  @Test func accessLossCancelsWalletRetry() async {
    var allowed = true
    var retries = 0
    let store = makeStore(hasAccess: { allowed }, isSignedIn: { true },
      counts: { .init(failed: [.wallet], canRetryWallet: true) },
      retryWalletSync: { retries += 1 })
    await store.allowWallet()
    store.shareWallet([testReadAccount.id])
    store.skipNotifications()
    await settle(store)
    store.retryWalletSync()
    #expect(store.isRetryingWallet)
    allowed = false
    store.accessChanged()
    await Task.yield()
    #expect(store.step == .subscribe)
    #expect(!store.isRetryingWallet && !store.canRetryWalletSync)
    #expect(retries == 0)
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
    store.skipWalletSharing()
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
    store.shareWallet([testReadAccount.id])
    #expect(store.step == .notifications)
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

  @Test func bareServerAddressesUseHTTPSAndExplicitSchemesStillGoThroughValidation() {
    #expect(SetupServerStep.address(" sure.example:443/path ") == "https://sure.example:443/path")
    #expect(SetupServerStep.address("https://sure.example") == "https://sure.example")
    #expect(SetupServerStep.address("http://sure.example") == "http://sure.example")
  }

  @Test func theDemoGoesStraightToTheImport() async {
    let store = makeStore(path: .demo)
    #expect(store.step == .importing)
    await settle(store)
    #expect(store.importPhase == .finished)
    #expect(!store.importFailed)
  }

  @Test func aDemoThatDoesNotAnswerCanBeTriedAgain() async {
    var works = false
    let store = makeStore(path: .demo, signInToDemo: { works })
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
    counts: @escaping () -> SetupStore.Counts = { .init(accounts: 4, transactions: 86, budgets: 9, wallet: 2) },
    retryWalletSync: (() async -> Void)? = nil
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
      reviewWallet: {
        .init(serverURL: URL(string: "https://sure.example")!, connectionID: "fixture", accounts: [
          .init(id: testReadAccount.id, name: "Apple Card", institutionName: "Wallet", kind: .liability, balance: testReadAccount.balance)
        ])
      },
      approveWallet: { _, ids in ids == [testReadAccount.id] },
      allowNotifications: { true }, signInToDemo: signInToDemo, runImport: runImport, counts: counts,
      retryWalletSync: retryWalletSync
    ))
  }
}
