import Foundation

extension FinanceAssembly {
  /// The account on the connected server. Its calls are sent live through the
  /// gated transport; deleting the account ends in the same path as Log Out.
  static func makeAccountManagement(connection services: ConnectionAssembly) -> AccountManagementStore {
    let connection = services.connection
    return AccountManagementStore(
      client: GatedAccountManagementClient(
        base: UserAccountAPIClient(transport: services.transport),
        gate: services.accessGate,
        serverURL: { [weak connection] in connection?.connectedServerURL }
      ),
      signOut: { [weak connection] in await connection?.logOut() }
    )
  }
}
