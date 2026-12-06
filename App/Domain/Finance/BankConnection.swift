import Foundation

/// A bank or broker feed that Sure syncs, with when it last finished.
///
/// Sure syncs a connection as a whole, so this time covers every account it
/// feeds. Sure does not say which accounts those are, so the time is never
/// shown against a single account.
struct BankConnection: Equatable, Identifiable, Sendable {
  enum Health: Equatable, Sendable {
    /// The last sync finished.
    case ok
    /// A sync is running now.
    case syncing
    /// The last sync failed; `lastSyncedAt` is the last one that finished.
    case failed
    /// The bank needs signing in again, which is done in Sure on the web.
    case needsReconnect
  }

  var id: UUID
  /// The institution's name, or the connection's own when Sure has none.
  var name: String
  /// Accounts in Sure that this connection feeds.
  var linkedAccountCount: Int
  /// When the last sync finished. Nil when none has.
  var lastSyncedAt: Date?
  var health: Health
}
