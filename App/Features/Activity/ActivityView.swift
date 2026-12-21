import SwiftUI

/// The Activity tab: every transaction from the last month in one list.
struct ActivityView: View {
  /// Nil while neither a Sure server nor Apple Wallet has anything to list.
  var storeFactory: TransactionHistoryStoreFactory?
  var accounts: AccountsView
  @Environment(\.receiptStore) private var receipts
  @State private var store: TransactionHistoryStore?

  var body: some View {
    NavigationStack {
      if let store {
        TransactionsView(store: store, isRoot: true)
      } else {
        nothingConnected.activityAddMenu(store: receipts, newTransaction: nil)
      }
    }
    .onAppear {
      if store == nil { store = storeFactory?.makeStore(for: .allActivity) }
    }
  }

  private var nothingConnected: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        PageTitle("Activity")
        Text("Nothing to show yet. Your transactions appear here once Apple Wallet or a Sure server is connected.")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .frame(maxWidth: .infinity, alignment: .leading)
          .cardSurface()
        NavigationLink {
          accounts
        } label: {
          DestinationRow(title: "Accounts", detail: "Connect Apple Wallet or Sure", systemImage: "building.columns")
        }
        .buttonStyle(RowButtonStyle())
        .rowGroup()
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .titleInPage("Activity")
  }
}
