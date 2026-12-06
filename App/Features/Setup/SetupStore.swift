import Foundation
import Observation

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
    /// The sign-on providers the Sure server at this address offers; nil
    /// when nothing answers there.
    var serverProviders: (String) async -> [SSOProvider]?
    /// False where this device cannot share Wallet accounts.
    var walletCanBeAsked: () -> Bool
    var walletAccess: () -> WalletAccess = { .notAsked }
    /// The Wallet accounts this app can read right now, by name.
    var walletAccounts: () -> [String] = { [] }
    /// Shows the system Wallet sheet; true when accounts were shared.
    var connectWallet: () async -> Bool
    var allowNotifications: () async -> Bool
    /// Signs in to the demo; false when it did not work.
    var signInToDemo: () async -> Bool
    /// Loads everything; `includesWallet` also sends Wallet to the server.
    var runImport: (_ path: Path, _ includesWallet: Bool) async -> Void
    var counts: () -> Counts
  }

  let path: Path
  private(set) var step: Step
  /// True while a step's own work runs: checking the server, a system sheet.
  private(set) var isBusy = false
  private(set) var serverProblem: String?
  /// What the server last checked offers besides a password and a passkey.
  private(set) var providers: [SSOProvider] = []
  private(set) var importPhase = ImportPhase.idle
  private(set) var includesWallet: Bool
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

  var walletAccess: WalletAccess { environment.walletAccess() }

  var canGoBack: Bool {
    guard !isBusy, step != firstStep else { return false }
    // Never back to the paywall: by the server step it is paid for.
    return step == .signIn || step == .secondFactor || step == .signUp
  }

  var items: [SetupImportItem] {
    let counts = environment.counts()
    var kinds: [SetupImportItem.Kind] = path == .wallet ? [] : [.accounts, .transactions, .budgets]
    if includesWallet { kinds.append(.wallet) }
    return kinds.map { kind in
      let state: SetupImportItem.State = switch importPhase {
      case .idle: .waiting
      case .failed: .failed
      case .running: (counts[kind] ?? 0) > 0 ? .done(count: counts[kind]) : .working
      case .finished: counts.failed.contains(kind) ? .failed : .done(count: counts[kind])
      }
      return SetupImportItem(kind: kind, state: state, note: state == .failed ? counts.notes[kind] : nil)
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
      importTask?.cancel()
      importPhase = .idle
      isBusy = false
      step = .subscribe
    }
  }

  /// Out of a failed import to enter the server and sign in again.
  func signInAgain() {
    guard step == .importing, importFailed, path == .server else { return }
    importPhase = .idle
    step = .server
  }

  /// What the import reports when nothing came in.
  var importProblem: String? {
    importFailed ? environment.counts().problem : nil
  }

  func submitServer(_ address: String) async {
    guard step == .server, !isBusy else { return }
    isBusy = true
    serverProblem = nil
    let found = await environment.serverProviders(address)
    isBusy = false
    guard step == .server else { return }
    if let found {
      providers = found
      step = .signIn
    } else {
      serverProblem = String(localized: "No Sure server answered at that address.")
    }
  }

  func serverAddressChanged() { serverProblem = nil }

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
    guard step == .signIn || step == .secondFactor || step == .server || step == .signUp else { return }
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
    includesWallet = await environment.connectWallet()
    isBusy = false
    // Refused: stay, so the step can say where to turn it on.
    if !includesWallet, environment.walletAccess() == .off { return }
    // Otherwise show what came of it before moving on.
    step = .walletCheck
  }

  /// The accounts the check step lists; empty when Wallet did not connect.
  var walletAccounts: [String] { includesWallet ? environment.walletAccounts() : [] }

  /// On from the check: with Wallet when it connected, without when not.
  func confirmWallet() {
    guard step == .walletCheck else { return }
    includesWallet = includesWallet && !environment.walletAccounts().isEmpty
    step = .notifications
  }

  /// Back from a check that failed for another go.
  func retryWallet() {
    guard step == .walletCheck else { return }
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
