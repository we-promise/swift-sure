import Foundation
#if os(iOS) && FINANCEKIT_ENABLED
import FinanceKit
#endif

/// Recheck without prompting. A pending batch may contain records from
/// accounts that have since been unshared in Wallet.
public enum FinanceKitSharingPermission {
  public static func allows(_ selected: [UUID]) async -> Bool {
    #if os(iOS) && FINANCEKIT_ENABLED && !targetEnvironment(simulator)
    guard !selected.isEmpty, FinanceStore.isDataAvailable(.financialData) else { return false }
    let store = FinanceStore.shared
    guard (try? await store.authorizationStatus()) == .authorized,
          let accounts = try? await store.accounts(query: AccountQuery()) else { return false }
    return Set(selected).isSubset(of: Set(accounts.map(\.id)))
    #else
    return false
    #endif
  }
}
