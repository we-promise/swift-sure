import Foundation
import Observation

/// The account on the connected Sure server: turning AI on and deleting the
/// account. Each is sent to the server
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

  enum DeleteState: Equatable {
    case idle
    case working
    case failed(String)
  }

  private(set) var ai = AIState.unknown
  private(set) var deletion = DeleteState.idle
  private var generation = 0

  private let client: any AccountManagementClient
  private let signOut: () async -> Void

  /// - Parameter signOut: The same path as Log Out, run once Sure confirms a
  ///   deletion.
  init(client: any AccountManagementClient, signOut: @escaping () async -> Void) {
    self.client = client
    self.signOut = signOut
  }

  var isBusy: Bool { deletion == .working }

  /// Forgets everything, for when the Sure session changes.
  func resetForSessionChange() {
    generation &+= 1
    ai = .unknown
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

  private enum Action { case ai, delete }

  private static func message(_ failure: DataFailure, for action: Action) -> String {
    switch (failure, action) {
    case (.authorization, .ai):
      String(localized: "This sign-in can’t turn AI on. It needs read and write access.")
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
