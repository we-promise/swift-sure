import Foundation

/// Which bank connection dates each Sure account, from the account IDs Sure
/// lists on each connection.
///
/// Only IDs decide: an account Sure does not list under any connection (one
/// entered by hand, or any account on a server too old to list them) gets
/// none. A connection being deleted or still waiting for its accounts to be
/// chosen dates nothing. When several connections feed one account, the one
/// that last finished a sync wins, since that is when the account's bank data
/// last arrived.
enum BankConnectionAccounts {
  static func connections(
    for accountIDs: some Sequence<UUID>,
    from connections: [BankConnection]
  ) -> [UUID: BankConnection] {
    let wanted = Set(accountIDs)
    var result: [UUID: BankConnection] = [:]
    for connection in connections where !connection.isPendingAccountSetup {
      for id in connection.accountIDs ?? [] where wanted.contains(id) {
        if let current = result[id], !isNewer(connection, than: current) { continue }
        result[id] = connection
      }
    }
    return result
  }

  /// A finished sync beats none; ties keep the first, so the answer does not
  /// depend on anything but the list's order.
  private static func isNewer(_ candidate: BankConnection, than current: BankConnection) -> Bool {
    switch (candidate.lastSyncedAt, current.lastSyncedAt) {
    case let (candidate?, current?): candidate > current
    case (.some, .none): true
    default: false
    }
  }
}
