import Foundation
import SureKit

/// Sends account changes to the connected server only while backend access
/// is allowed for it. The gated transport underneath is still the last check.
struct GatedAccountManagementClient: AccountManagementClient {
  var base: UserAccountAPIClient
  var gate: BackendAccessGate
  /// The server the session is committed to; nil when signed out.
  var serverURL: @MainActor () -> URL?

  func enableAI() async throws -> Bool {
    try await allowed()
    return try await base.enableAI()
  }

  func startReset() async throws {
    try await allowed()
    try await base.startReset()
  }

  func resetStatus() async throws -> AccountResetStatus {
    try await allowed()
    return try await base.resetStatus()
  }

  func deleteAccount() async throws {
    try await allowed()
    try await base.deleteAccount()
  }

  // Checked before the request only: once Sure has answered a reset or a
  // deletion, the answer stands whatever the subscription does next.
  private func allowed() async throws {
    guard let server = await serverURL() else { throw DataFailure.authentication }
    try gate.check(for: server)
  }
}
