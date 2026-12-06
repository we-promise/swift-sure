import Foundation

/// The account itself on a Sure server: its AI switch, a reset of the
/// household's data, and deleting the account. Each call goes to the server;
/// nothing is cached or queued.
protocol AccountManagementClient {
  /// Turns AI on for the signed-in user and returns what the server now says.
  func enableAI() async throws -> Bool
  /// Asks Sure to remove the household's financial data. Sure does the work
  /// in the background; `resetStatus()` says how far it has got.
  func startReset() async throws
  func resetStatus() async throws -> AccountResetStatus
  /// Permanently deactivates the signed-in account. Cannot be undone.
  func deleteAccount() async throws
}
