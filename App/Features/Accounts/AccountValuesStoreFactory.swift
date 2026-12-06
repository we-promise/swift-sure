import SwiftUI

/// Makes the store behind one Sure account's balance and values screen.
@MainActor
struct AccountValuesStoreFactory {
  var client: any AccountValuesClient
  var calendar: Calendar
  var now: () -> Date
  var accounts: () -> [FinanceAccount]
  /// Called after Sure takes a recorded value.
  var didChange: () -> Void = {}

  /// Nil for an account Sure does not hold, such as one from Apple Wallet.
  func makeStore(accountID: UUID) -> AccountValuesStore? {
    guard let account = accounts().first(where: { $0.id == accountID }) else { return nil }
    return AccountValuesStore(
      account: .init(
        id: account.id, name: account.name, currency: account.balance.currency,
        isLiability: account.isLiability ?? (account.kind == .credit)
      ),
      client: client, calendar: calendar, now: now, didChange: didChange
    )
  }
}

extension EnvironmentValues {
  /// Nil while no Sure server is connected: balance history and recorded
  /// values come from Sure.
  @Entry var accountValues: AccountValuesStoreFactory? = nil
}
