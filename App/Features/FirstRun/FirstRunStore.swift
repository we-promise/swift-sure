import Foundation
import Observation

/// First-run state: the intro, then the choice between Wallet, a Sure server
/// and the demo, and what each choice starts.
@MainActor
@Observable
final class FirstRunStore {
  enum Step: Equatable {
    case intro
    case choosing
  }

  enum Phase: Equatable {
    case idle
    case requestingWallet
    case finished(Outcome)
  }

  enum Outcome: Equatable {
    /// Wallet access was granted; land where the local spending preview shows.
    case walletConnected
    /// The person wants their own Sure server: subscription, then sign-in.
    case connectServer
    /// The person chose the live demo.
    case exploreDemo
  }

  private(set) var configuration: FirstRunConfiguration
  private(set) var copy: FirstRunCopy
  private(set) var market: FirstRunMarket
  private(set) var step = Step.intro
  private(set) var phase = Phase.idle
  /// The system Wallet sheet was dismissed without sharing.
  private(set) var walletDeclined = false
  /// Setup after the choice is over too; the cover can come down.
  private(set) var isClosed = false
  /// Wallet without a Sure server is held back; its row is tagged "Soon".
  private(set) var walletComingSoon: Bool

  let walletAvailable: Bool
  private let serverOffer: () -> FirstRunServerOffer
  private let connectWallet: () async -> Bool
  private let markCompleted: () -> Void
  private let openWalletEarly: () -> Void

  init(
    configuration: FirstRunConfiguration,
    walletAvailable: Bool,
    walletComingSoon: Bool = false,
    openWalletEarly: @escaping () -> Void = {},
    serverOffer: @escaping () -> FirstRunServerOffer,
    connectWallet: @escaping () async -> Bool,
    markCompleted: @escaping () -> Void
  ) {
    self.configuration = configuration
    self.walletAvailable = walletAvailable
    self.walletComingSoon = walletComingSoon
    self.openWalletEarly = openWalletEarly
    self.serverOffer = serverOffer
    self.connectWallet = connectWallet
    self.markCompleted = markCompleted
    let market = FirstRunMarket.market(for: configuration.region)
    self.market = market
    copy = FirstRunCopy.make(market: market)
  }

  /// Read while rendering, so the server row follows App Store prices as they load.
  var choices: [FirstRunChoice] {
    copy.choices(
      walletAvailable: walletAvailable, walletDeclined: walletDeclined,
      walletComingSoon: walletComingSoon, serverOffer: serverOffer()
    )
  }

  var isBusy: Bool { phase == .requestingWallet }
  var isFinished: Bool {
    if case .finished = phase { return true }
    return false
  }

  var outcome: Outcome? {
    if case .finished(let outcome) = phase { return outcome }
    return nil
  }

  func showChoices() {
    guard phase == .idle else { return }
    step = .choosing
  }

  func back() {
    guard phase == .idle else { return }
    step = .intro
  }

  func choose(_ kind: FirstRunChoice.Kind) async {
    guard step == .choosing, phase == .idle else { return }
    switch kind {
    case .demo:
      finish(.exploreDemo)
    case .server:
      finish(.connectServer)
    case .wallet:
      guard walletAvailable, !walletComingSoon else { return }
      phase = .requestingWallet
      let authorized = await connectWallet()
      guard phase == .requestingWallet else { return }
      if authorized {
        finish(.walletConnected)
      } else {
        // Declining the system sheet leaves the other two choices open.
        walletDeclined = true
        phase = .idle
      }
    }
  }

  /// Back from setup to the choice, as if nothing had been picked.
  func reopen() {
    guard isFinished, !isClosed else { return }
    phase = .idle
  }

  /// Setup is done. Only now is first run recorded as complete, so quitting
  /// part-way brings it back on the next launch.
  func close() {
    guard !isClosed else { return }
    isClosed = true
    markCompleted()
  }

  /// The hidden way in for testing: opens Wallet without a Sure server on
  /// this device from now on.
  func revealWallet() {
    guard walletComingSoon else { return }
    walletComingSoon = false
    openWalletEarly()
  }

  /// Design-comparison hook; replaces copy without restarting first run.
  func apply(region: FirstRunRegion) {
    configuration.region = region
    market = FirstRunMarket.market(for: region)
    copy = FirstRunCopy.make(market: market)
  }

  private func finish(_ outcome: Outcome) {
    phase = .finished(outcome)
  }
}
