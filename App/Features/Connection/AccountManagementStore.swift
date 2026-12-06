import Foundation
import Observation

/// The account on the connected Sure server: turning AI on, resetting the
/// household's data and deleting the account. Each is sent to the server
/// first and shown as the server answers; nothing changes here beforehand.
@MainActor
@Observable
final class AccountManagementStore {
  enum AIState: Equatable {
    /// Sure only says whether AI is on in answer to turning it on.
    case unknown
    case working
    case on
    /// Sure answered, and AI is still off.
    case off
    case failed(String)
  }

  enum ResetState: Equatable {
    case idle
    /// Asked; Sure has not answered yet.
    case starting
    /// Sure is removing data. `remaining` is nil until the first check.
    case running(remaining: Int?)
    case finished
    /// Sure took the reset, but the app stopped watching before it finished.
    case unconfirmed(remaining: Int?)
    /// Sure did not take the reset. Nothing was removed.
    case failed(String)
  }

  enum DeleteState: Equatable {
    case idle
    case working
    case failed(String)
  }

  private(set) var ai = AIState.unknown
  private(set) var reset = ResetState.idle
  private(set) var deletion = DeleteState.idle
  /// The most records a check has counted, for showing how far a reset is.
  private var resetTotal: Int?
  private var resetTask: Task<Bool, Never>?
  private var generation = 0

  private let client: any AccountManagementClient
  private let polling: AccountResetPolling
  private let wait: (Duration) async throws -> Void
  private let signOut: () async -> Void
  private let didReset: () async -> Void

  /// - Parameters:
  ///   - wait: Pauses between checks on a reset; injected so tests do not sleep.
  ///   - signOut: The same path as Log Out, run once Sure confirms a deletion.
  ///   - didReset: Drops what was downloaded once Sure has taken a reset.
  init(
    client: any AccountManagementClient,
    polling: AccountResetPolling = .live,
    wait: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
    signOut: @escaping () async -> Void,
    didReset: @escaping () async -> Void = {}
  ) {
    self.client = client
    self.polling = polling
    self.wait = wait
    self.signOut = signOut
    self.didReset = didReset
  }

  var isResetting: Bool {
    switch reset {
    case .starting, .running: true
    default: false
    }
  }

  var isBusy: Bool { isResetting || deletion == .working }

  /// How much of a running reset is done, from nothing to all of it. Nil
  /// until two checks have something to compare.
  var resetProgress: Double? {
    guard case .running(let remaining?) = reset, let resetTotal, resetTotal > 0 else { return nil }
    return min(1, max(0, 1 - Double(remaining) / Double(resetTotal)))
  }

  /// Forgets everything, for when the Sure session changes.
  func resetForSessionChange() {
    generation &+= 1
    resetTask?.cancel()
    resetTask = nil
    resetTotal = nil
    ai = .unknown
    reset = .idle
    deletion = .idle
  }

  func enableAI() async {
    guard ai != .working, ai != .on else { return }
    let request = generation
    ai = .working
    do {
      let isOn = try await client.enableAI()
      guard request == generation else { return }
      ai = isOn ? .on : .off
    } catch {
      guard request == generation else { return }
      let failure = DataFailure(error)
      ai = failure == .cancelled ? .unknown : .failed(Self.message(failure, for: .ai))
    }
  }

  /// Asks Sure to remove the household's data, then watches until it is done,
  /// the checks run out, or `stopWatchingReset()` is called.
  func resetData() async {
    guard !isBusy else { return }
    let request = generation
    reset = .starting
    resetTotal = nil
    let task = Task { await runReset(request) }
    resetTask = task
    let wasTaken = await task.value
    guard request == generation else { return }
    resetTask = nil
    // Outside the watching task, which may have been cancelled.
    if wasTaken { await didReset() }
  }

  /// Stops asking how the reset is going. It does not stop the reset: Sure
  /// has no way to call one back.
  func stopWatchingReset() {
    guard case .running = reset else { return }
    resetTask?.cancel()
  }

  /// One more look at a reset the app stopped watching.
  func checkReset() async {
    guard case .unconfirmed(let last) = reset, deletion != .working else { return }
    let request = generation
    do {
      let status = try await client.resetStatus()
      guard request == generation else { return }
      reset = status.isComplete ? .finished : .unconfirmed(remaining: status.remaining)
      if status.isComplete { await didReset() }
    } catch {
      guard request == generation else { return }
      reset = .unconfirmed(remaining: last)
    }
  }

  /// Deletes the account. The app signs out only after Sure confirms.
  func deleteAccount() async {
    guard !isBusy else { return }
    let request = generation
    deletion = .working
    do {
      try await client.deleteAccount()
    } catch {
      guard request == generation else { return }
      let failure = DataFailure(error)
      deletion = failure == .cancelled ? .idle : .failed(Self.message(failure, for: .delete))
      return
    }
    guard request == generation else { return }
    await signOut()
    deletion = .idle
  }

  /// True once Sure has taken the reset, whether or not it was seen to finish.
  private func runReset(_ request: Int) async -> Bool {
    do {
      try await client.startReset()
    } catch {
      guard request == generation else { return false }
      let failure = DataFailure(error)
      reset = failure == .cancelled ? .idle : .failed(Self.message(failure, for: .reset))
      return false
    }
    guard request == generation else { return false }
    reset = .running(remaining: nil)
    var last: Int?
    do {
      for _ in 0..<polling.maxChecks {
        try await wait(polling.interval)
        try Task.checkCancellation()
        let status = try await client.resetStatus()
        guard request == generation else { return false }
        if status.isComplete {
          reset = .finished
          return true
        }
        last = status.remaining
        resetTotal = max(resetTotal ?? 0, status.remaining)
        reset = .running(remaining: status.remaining)
      }
    } catch {
      // The reset itself is under way; only the watching stopped.
      guard request == generation else { return false }
    }
    reset = .unconfirmed(remaining: last)
    return true
  }

  private enum Action { case ai, reset, delete }

  private static func message(_ failure: DataFailure, for action: Action) -> String {
    switch (failure, action) {
    case (.authorization, .ai):
      String(localized: "This sign-in can’t turn AI on. It needs read and write access.")
    case (.authorization, .reset):
      String(localized: "This sign-in can’t reset the account. It needs a household admin with read and write access.")
    case (.authorization, .delete):
      String(localized: "This sign-in can’t delete the account. It needs read and write access.")
    case (.validation, .delete):
      String(localized: "Sure couldn’t delete this account. Nothing was changed.")
    case (.offline, _):
      String(localized: "Couldn’t reach Sure. Try again.")
    case (.authentication, _):
      String(localized: "Sure didn’t accept this sign-in. Log out and sign in again.")
    case (.subscription, _):
      String(localized: "An active subscription is needed to change this Sure account.")
    default:
      failure.localizedDescription
    }
  }
}
