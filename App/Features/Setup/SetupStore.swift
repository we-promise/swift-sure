import Foundation
import Observation
import SureKit

/// Setup after the first choice: which step is showing and what moves it on.
/// The screens send intents here; the work itself is injected.
@MainActor
@Observable
final class SetupStore {
  enum Path: String, Equatable, Sendable {
    /// The person's own Sure server: subscribe, address, sign in, Wallet,
    /// alerts, import.
    case server
    /// Sure's public demo: straight to the import.
    case demo
    /// Apple Wallet without a server; Wallet access was given on the chooser.
    case wallet
  }

  enum Step: Equatable, Sendable {
    case subscribe, server, signIn, secondFactor, wallet, walletCheck, notifications, importing
    /// A new account on the server, reached from sign-in.
    case signUp
  }

  /// Where iOS stands on Wallet for this app. It only ever asks once: after
  /// that the answer is kept, and can be changed in Settings alone.
  enum WalletAccess: Equatable, Sendable { case notAsked, allowed, off }

  enum ImportPhase: Equatable, Sendable {
    case idle, running, finished
    /// The import could not start, e.g. the demo did not answer.
    case failed
  }

  /// What the import has brought in so far, read while rendering.
  struct Counts: Equatable, Sendable {
    var accounts: Int? = 0
    /// Nil until the server's own total is known; never a partial count.
    var transactions: Int? = 0
    var budgets: Int? = 0
    var wallet: Int? = 0
    var failed: Set<SetupImportItem.Kind> = []
    /// Why the first thing that failed did, in words for the person.
    var problem: String?
    /// Why one kind failed, shown on its own row.
    var notes: [SetupImportItem.Kind: String] = [:]
    var canRetryWallet = false
    var walletPending = false

    subscript(kind: SetupImportItem.Kind) -> Int? {
      switch kind {
      case .accounts: accounts
      case .transactions: transactions
      case .budgets: budgets
      case .wallet: wallet
      }
    }
  }

  struct Environment {
    var hasAccess: () -> Bool
    var isSignedIn: () -> Bool
    /// Asks the address for a Sure server: the sign-on providers it offers,
    /// or why nothing answered.
    var checkServer: (String) async -> ServerCheck
    /// Keeps a check for the details a person can share and for telemetry.
    /// Called only for a check still current when it ends.
    var recordServerCheck: (ServerCheckReport) -> Void = { _ in }
    /// What the last checks came to, as text the person can share.
    var troubleshootingDetails: () -> String = { "" }
    /// False where this device cannot share Wallet accounts.
    var walletCanBeAsked: () -> Bool
    var walletAccess: () -> WalletAccess = { .notAsked }
    /// The Wallet accounts this app can read right now, by name.
    var walletAccounts: () -> [String] = { [] }
    /// True when the device can read Wallet accounts locally.
    var connectWallet: () async -> Bool
    var reviewWallet: () -> WalletSharingReview? = { nil }
    var approveWallet: (WalletSharingReview, Set<UUID>) -> Bool = { _, _ in false }
    var allowNotifications: () async -> Bool
    /// Signs in to the demo; false when it did not work.
    var signInToDemo: () async -> Bool
    /// Loads everything; `includesWallet` also sends Wallet to the server.
    var runImport: (_ path: Path, _ includesWallet: Bool) async -> Void
    var counts: () -> Counts
    var retryWalletSync: (() async -> Void)? = nil
  }

  let path: Path
  private(set) var goingBack = false
  private(set) var step: Step {
    didSet {
      switch (oldValue, step) {
      case (.signIn, .server), (.secondFactor, .signIn), (.signUp, .signIn), (.walletCheck, .wallet):
        goingBack = true
      default: goingBack = false
      }
    }
  }
  /// True while a step's own work runs: checking the server, a system sheet.
  private(set) var isBusy = false
  private(set) var serverProblem: String?
  /// Shareable details of the failed check, while its problem shows.
  private(set) var serverDetails: String?
  /// The guide to leaving Sure's API outside a sign-in gateway, shown only
  /// when the check met one.
  private(set) var serverGuide: URL?
  /// Moves on with every check, address change and close, so a check that
  /// ends after any of them is dropped instead of shown or recorded.
  private var serverCheckID = 0
  /// What the server last checked offers besides a password and a passkey.
  private(set) var providers: [SSOProvider] = []
  private(set) var importPhase = ImportPhase.idle
  private(set) var includesWallet: Bool
  private(set) var walletReview: WalletSharingReview?
  /// The step setup opened on; there is nothing before it to go back to.
  private let firstStep: Step
  private let environment: Environment
  private var importTask: Task<Void, Never>?
  private var interruptedImport = false

  init(path: Path, environment: Environment, startingAt step: Step? = nil) {
    self.path = path
    self.environment = environment
    includesWallet = path == .wallet
    let first: Step = switch path {
    case .demo, .wallet: .importing
    case .server:
      if !environment.hasAccess() { .subscribe } else if environment.isSignedIn() { .wallet } else { .server }
    }
    firstStep = step ?? first
    self.step = step ?? first
    if self.step == .wallet, !environment.walletCanBeAsked() { self.step = .notifications }
    if self.step == .importing { startImport() }
  }

  private(set) var isRetryingWallet = false
  private var countsBeforeWalletRetry: Counts?

  var canRetryWalletSync: Bool {
    guard path == .server, step == .importing, includesWallet, importPhase == .finished,
          !isRetryingWallet, environment.retryWalletSync != nil, environment.hasAccess() else { return false }
    let counts = environment.counts()
    return (counts.failed.contains(.wallet) || counts.walletPending) && counts.canRetryWallet
  }

  func retryWalletSync() {
    guard canRetryWalletSync, let retry = environment.retryWalletSync else { return }
    if countsBeforeWalletRetry == nil { countsBeforeWalletRetry = environment.counts() }
    isRetryingWallet = true
    importTask = Task { [weak self] in
      guard !Task.isCancelled else { return }
      await retry()
      if !Task.isCancelled { self?.isRetryingWallet = false }
    }
  }

  var walletAccess: WalletAccess { environment.walletAccess() }

  var canGoBack: Bool {
    guard !isBusy, step != firstStep else { return false }
    // Never back to the paywall: by the server step it is paid for.
    return step == .signIn || step == .secondFactor || step == .signUp
  }

  var items: [SetupImportItem] {
    let current = environment.counts()
    var kinds: [SetupImportItem.Kind] = path == .wallet ? [] : [.accounts, .transactions, .budgets]
    if includesWallet { kinds.append(.wallet) }
    return kinds.map { kind in
      let counts = kind == .wallet ? current : countsBeforeWalletRetry ?? current
      let state: SetupImportItem.State = switch importPhase {
      case .idle: .waiting
      case .failed: .failed
      // A local count is not proof of upload. Keep the last row open until
      // the import returns so the demo and success feedback wait for it too.
      case .running: kind != kinds.last && (counts[kind] ?? 0) > 0 ? .done(count: counts[kind]) : .working
      case .finished where kind == .wallet && isRetryingWallet: .working
      case .finished where kind == .wallet && counts.walletPending: .pending
      case .finished: counts.failed.contains(kind) ? .failed : .done(count: counts[kind])
      }
      if kind == .accounts, current.failed.contains(.accounts), case .done = state, countsBeforeWalletRetry != nil {
        return SetupImportItem(kind: kind, state: state, note: String(localized: "Imported. Couldn’t refresh after Wallet sync."))
      }
      let names = kind == .wallet && path == .server ? walletAccounts.joined(separator: ", ") : ""
      return SetupImportItem(kind: kind, state: state,
        note: state == .failed || state == .pending ? counts.notes[kind] : (names.isEmpty ? nil : names))
    }
  }

  /// Nothing came in at all: say so and offer another go.
  var importFailed: Bool {
    guard importPhase != .failed else { return true }
    guard importPhase == .finished else { return false }
    let items = items
    return !items.isEmpty && items.allSatisfy { $0.state == .failed }
  }

  /// The subscription started or stopped. Starting moves on from the
  /// paywall; stopping part-way comes back to it, since nothing after it can
  /// reach the server without one.
  func accessChanged() {
    guard path == .server else { return }
    if environment.hasAccess() {
      guard step == .subscribe else { return }
      if !environment.isSignedIn() {
        step = .server
      } else if interruptedImport {
        startImport()
      } else {
        step = environment.walletCanBeAsked() ? .wallet : .notifications
      }
      interruptedImport = false
    } else if step != .subscribe {
      interruptedImport = step == .importing
      walletReview = nil
      importTask?.cancel()
      isRetryingWallet = false
      importPhase = .idle
      isBusy = false
      step = .subscribe
    }
  }

  /// Out of a failed import to enter the server and sign in again.
  func signInAgain() {
    guard step == .importing, importFailed, path == .server else { return }
    includesWallet = false
    importPhase = .idle
    step = .server
  }

  /// What the import reports when nothing came in.
  var importProblem: String? {
    importFailed ? environment.counts().problem : nil
  }

  func submitServer(_ address: String) async {
    guard step == .server, !isBusy else { return }
    serverCheckID += 1
    let checkID = serverCheckID
    isBusy = true
    serverProblem = nil
    serverDetails = nil
    serverGuide = nil
    let check = await environment.checkServer(address)
    guard checkID == serverCheckID else { return }
    isBusy = false
    guard step == .server else { return }
    environment.recordServerCheck(check.report)
    if let found = check.providers {
      providers = found
      step = .signIn
    } else if let failure = check.report.failure, failure != .cancelled {
      serverProblem = Self.problem(failure, httpStatus: check.report.httpStatus)
      serverDetails = environment.troubleshootingDetails()
      if failure == .signInGateway { serverGuide = InterceptedAnswer.setupGuideURL }
    }
  }

  func serverAddressChanged() {
    dropServerCheck()
    serverProblem = nil
    serverDetails = nil
    serverGuide = nil
  }

  /// Setup is closing: a check still running is not shown or recorded.
  func close() { dropServerCheck() }

  private func dropServerCheck() {
    guard isBusy, step == .server else { return }
    serverCheckID += 1
    isBusy = false
  }

  /// Why no server answered, in words that say what to try next.
  static func problem(_ failure: ServerCheckFailure, httpStatus: Int?) -> String {
    switch failure {
    case .invalidAddress:
      String(localized: "Check the server address and try again.")
    case .subscription:
      String(localized: "Your contribution couldn’t be confirmed, so the app won’t reach this server. Consider helping the project operate.")
    case .offline:
      String(localized: "This device is offline. Connect to the internet and try again.")
    case .hostNotFound:
      String(localized: "No server has that address. Check the spelling, and that Tailscale or your VPN is on if you use one.")
    case .cannotConnect:
      String(localized: "The server didn’t accept the connection. Check that Sure is running, and that Tailscale or your VPN is on if you use one.")
    case .timedOut:
      String(localized: "The server took too long to answer. A new Tailscale or self-hosted address can be slow the first time, so try again.")
    case .certificate:
      String(localized: "The server’s HTTPS certificate isn’t trusted on this device.")
    case .serverError:
      if let httpStatus {
        String(localized: "Something answered, but with an error (HTTP \(httpStatus)). Check that Sure is running.")
      } else {
        String(localized: "Something answered, but with an error. Check that Sure is running.")
      }
    case .signInGateway:
      InterceptedAnswer.signInGateway.message
    case .movedAddress:
      InterceptedAnswer.movedAddress.message
    case .cancelled, .unknown:
      String(localized: "No Sure server answered at that address.")
    }
  }

  /// Sign-in asked for, or stopped asking for, a second factor.
  func secondFactorRequired(_ required: Bool) {
    if required, step == .signIn { step = .secondFactor }
    if !required, step == .secondFactor { step = .signIn }
  }

  /// From sign-in to making a new account instead.
  func showSignUp() {
    guard step == .signIn, !isBusy else { return }
    step = .signUp
  }

  func signedIn() {
    guard path == .server, step == .signIn || step == .secondFactor || step == .signUp else { return }
    guard environment.hasAccess() else { return }
    step = environment.walletCanBeAsked() ? .wallet : .notifications
  }

  func back() {
    guard canGoBack else { return }
    switch step {
    case .signIn: step = .server
    case .secondFactor, .signUp: step = .signIn
    default: break
    }
  }

  func allowWallet() async {
    guard step == .wallet, !isBusy else { return }
    isBusy = true
    let connected = await environment.connectWallet()
    isBusy = false
    guard step == .wallet, !Task.isCancelled, environment.hasAccess() else { return }
    includesWallet = false
    if !connected, environment.walletAccess() == .off { return }
    walletReview = connected ? environment.reviewWallet() : nil
    step = .walletCheck
  }

  /// Only approved accounts appear in the server import.
  var walletAccounts: [String] { includesWallet ? environment.walletAccounts() : [] }

  func shareWallet(_ ids: Set<UUID>) {
    guard step == .walletCheck, let walletReview, !ids.isEmpty, environment.hasAccess() else { return }
    guard environment.approveWallet(walletReview, ids) else { retryWallet(); return }
    self.walletReview = nil
    includesWallet = true
    step = .notifications
  }

  /// Continue without sharing from a failed or cancelled review.
  func skipWalletSharing() {
    guard step == .walletCheck else { return }
    walletReview = nil
    includesWallet = false
    step = .notifications
  }

  /// Back from a check that failed for another go.
  func retryWallet() {
    guard step == .walletCheck else { return }
    walletReview = nil
    includesWallet = false
    step = .wallet
  }

  func skipWallet() {
    guard step == .wallet, !isBusy else { return }
    step = .notifications
  }

  func allowNotifications() async {
    guard step == .notifications, !isBusy else { return }
    isBusy = true
    _ = await environment.allowNotifications()
    isBusy = false
    startImport()
  }

  func skipNotifications() {
    guard step == .notifications, !isBusy else { return }
    startImport()
  }

  func retryImport() {
    guard step == .importing, importFailed else { return }
    startImport()
  }

  private func startImport() {
    countsBeforeWalletRetry = nil
    step = .importing
    importPhase = .running
    importTask?.cancel()
    importTask = Task { [weak self] in
      guard let self else { return }
      if path == .demo, !(await environment.signInToDemo()) {
        if !Task.isCancelled { importPhase = .failed }
        return
      }
      await environment.runImport(path, includesWallet)
      if !Task.isCancelled { importPhase = .finished }
    }
  }
}
