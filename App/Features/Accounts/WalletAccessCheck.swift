import Foundation

/// Whether Apple Wallet, once working, still is. iOS lets the person change
/// Wallet access in Settings at any time and tells the app nothing, so this
/// compares what the app last saw working with what it sees now.
enum WalletAccessCheck {
  /// Set once Wallet has been read with at least one account.
  static let storageKey = "sureWalletWasWorking"

  enum Problem: Equatable, Sendable {
    /// Access was taken away, or reset so that iOS would ask again.
    case turnedOff
    /// Access is on but every account was unshared.
    case accountsGone
    /// Wallet did not answer; what is shown may be old.
    case unreadable
    /// Wallet reads fine but no longer reaches the Sure server.
    case syncStopped
  }

  static func problem(
    wasWorking: Bool, wallet: AppleCardConnectionStore.State, accountCount: Int,
    sync: FinanceKitSyncStore.State
  ) -> Problem? {
    guard wasWorking else { return nil }
    switch wallet {
    case .denied, .ready: return .turnedOff
    case .failed: return .unreadable
    case .authorized:
      if accountCount == 0 { return .accountsGone }
    // Still finding out, or a device without Wallet: nothing to report.
    case .idle, .checking, .connecting, .unavailable: return nil
    }
    switch sync {
    case .failed, .repairRequired: return .syncStopped
    default: return nil
    }
  }
}
