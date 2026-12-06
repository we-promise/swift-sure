import Foundation

/// How much of the household's data a reset still has to remove.
struct AccountResetStatus: Equatable, Sendable {
  var isComplete: Bool
  /// Records Sure still counts across everything a reset removes.
  var remaining: Int
}
