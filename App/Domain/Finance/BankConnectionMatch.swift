import Foundation

/// Which bank connection feeds which account, worked out from what Sure
/// sends, since Sure does not say.
///
/// An account names its institution and a connection names its
/// institution and how many accounts it feeds. A connection is matched only
/// when exactly that many accounts carry its name and no other connection
/// has the same name. Anything less certain matches nothing, so an account
/// shows no sync time rather than another bank's.
///
/// What this cannot see: an account entered by hand whose institution was
/// typed to match a connection, while one of that connection's own accounts
/// carries a different name. The counts then still agree. Aggregators that
/// cover several banks (SimpleFIN, Lunch Flow) usually name themselves, so
/// their accounts usually match nothing.
enum BankConnectionMatch {
  struct Account: Equatable, Sendable {
    var id: UUID
    var institution: String?
  }

  static func connections(for accounts: [Account], from connections: [BankConnection]) -> [UUID: BankConnection] {
    let byName = Dictionary(grouping: connections) { key($0.name) }
    let accountsByName = Dictionary(grouping: accounts.filter { $0.institution != nil }) { key($0.institution ?? "") }
    var result: [UUID: BankConnection] = [:]
    for (name, sameName) in byName where !name.isEmpty {
      guard sameName.count == 1, let connection = sameName.first, connection.linkedAccountCount > 0,
            let matched = accountsByName[name], matched.count == connection.linkedAccountCount else { continue }
      for account in matched { result[account.id] = connection }
    }
    return result
  }

  private static func key(_ name: String) -> String {
    name.trimmingCharacters(in: .whitespacesAndNewlines)
      .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
  }
}
