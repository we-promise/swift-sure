import Foundation

/// How often, and how many times, the app asks Sure how a reset is going.
struct AccountResetPolling: Equatable, Sendable {
  var interval: Duration
  var maxChecks: Int

  /// Every two seconds for three minutes, then the app stops watching.
  static let live = AccountResetPolling(interval: .seconds(2), maxChecks: 90)
}
