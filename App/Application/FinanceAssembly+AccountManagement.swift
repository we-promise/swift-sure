import Foundation

extension FinanceAssembly {
  /// The account on the connected server. Its calls are sent live through the
  /// gated transport; deleting the account ends in the same path as Log Out.
  static func makeAccountManagement(
    connection services: ConnectionAssembly,
    financeData: FinanceDataStore,
    transactionHistory: TransactionHistoryStoreFactory,
    bills: BillsStore
  ) -> AccountManagementStore {
    let connection = services.connection
    let lifecycle = services.lifecycle
    return AccountManagementStore(
      client: GatedAccountManagementClient(
        base: UserAccountAPIClient(transport: services.transport),
        gate: services.accessGate,
        serverURL: { [weak connection] in connection?.connectedServerURL }
      ),
      signOut: { [weak connection] in await connection?.logOut() },
      didReset: {
        // What was downloaded describes data Sure has now removed.
        try? await lifecycle.clearOfflineResponses()
        transactionHistory.invalidateStores()
        bills.reset()
        await financeData.refresh()
      }
    )
  }
}
