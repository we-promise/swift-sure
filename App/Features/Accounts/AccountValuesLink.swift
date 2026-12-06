import SwiftUI

/// Adds the way from an account's transactions to its balance history and
/// recorded values. Only a Sure account gets it, and only while a Sure
/// server is connected; Apple Wallet's accounts are left as they are.
struct AccountValuesLink: ViewModifier {
  @Environment(\.accountValues) private var factory
  var account: AccountsListing.Row

  func body(content: Content) -> some View {
    if account.source == .sure, let store = factory?.makeStore(accountID: account.id) {
      content.toolbar {
        ToolbarItem(placement: .primaryAction) {
          NavigationLink {
            AccountValuesView(store: store)
          } label: {
            Label("Balance and values", systemImage: "chart.line.uptrend.xyaxis")
          }
          .accessibilityHint("Shows this account’s balance over time and its recorded values")
        }
      }
    } else {
      content
    }
  }
}
