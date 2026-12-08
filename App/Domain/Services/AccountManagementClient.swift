import Foundation

/// The account itself on a Sure server: its AI switch and deleting the
/// account. Sure's household reset is left to its web app. Each call goes to the server;
/// nothing is cached or queued.
protocol AccountManagementClient {
  /// Turns AI on for the signed-in user and returns what the server now says.
  func enableAI() async throws -> Bool
  /// Permanently deactivates the signed-in account. Cannot be undone.
  func deleteAccount() async throws
}
