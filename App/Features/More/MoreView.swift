import SwiftUI

/// The More tab: every screen that has no tab of its own, named and grouped
/// in plain view.
struct MoreView: View {
  @Environment(\.settingsServices) private var settingsServices
  @Environment(\.showSignIn) private var showSignIn
  @Environment(\.syncStatus) private var syncStatus
  @Environment(\.receiptStore) private var receipts
  var connection: SureConnection
  var hasSyncAccess: Bool
  var accounts: AccountsView

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: SureTheme.gap) {
          PageTitle("More")
          MoreSection(title: "Money") {
            NavigationLink {
              accounts
            } label: {
              DestinationRow(title: "Accounts", detail: "Balances and Apple Wallet", systemImage: "building.columns")
            }
            if let receipts {
              NavigationLink {
                ReceiptsView(store: receipts)
              } label: {
                DestinationRow(title: "Receipts", detail: "Scans, photos and PDFs", systemImage: "tray", badge: receipts.reviewCount)
                  .accessibilityValue(receipts.reviewCount > 0 ? Text("\(receipts.reviewCount) to review") : Text(""))
              }
            }
            NavigationLink {
              BillsView(hasSyncAccess: hasSyncAccess)
            } label: {
              DestinationRow(title: "Bills", detail: "What is due and what repeats", systemImage: "calendar")
            }
            NavigationLink {
              InvestmentsView(hasSyncAccess: hasSyncAccess)
            } label: {
              DestinationRow(title: "Investments", detail: "Holdings, trades and prices", systemImage: "chart.line.uptrend.xyaxis")
            }
            NavigationLink {
              RulesView(hasSyncAccess: hasSyncAccess)
            } label: {
              DestinationRow(title: "Rules", detail: "What Sure does to new transactions", systemImage: "arrow.triangle.branch")
            }
            // Only Sure syncs, so the row is there only with a Sure server.
            if let syncStatus {
              NavigationLink {
                SyncStatusView(store: syncStatus, bankConnections: accounts.bankConnections)
              } label: {
                DestinationRow(title: "Sync status", detail: "When Sure last fetched fresh data", systemImage: "arrow.triangle.2.circlepath")
              }
            }
            NavigationLink {
              TagsView(hasSyncAccess: hasSyncAccess)
            } label: {
              DestinationRow(title: "Tags", detail: "Your own labels for transactions", systemImage: "tag")
            }
            NavigationLink {
              TransfersView(hasSyncAccess: hasSyncAccess)
            } label: {
              DestinationRow(title: "Transfers", detail: "Money moved between your accounts", systemImage: "arrow.left.arrow.right")
            }
          }
          MoreSection(title: "Your data") {
            NavigationLink {
              ImportsView(hasSyncAccess: hasSyncAccess)
            } label: {
              DestinationRow(title: "Imports", detail: "Bring a file of transactions into Sure", systemImage: "square.and.arrow.down")
            }
            NavigationLink {
              ExportsView(hasSyncAccess: hasSyncAccess)
            } label: {
              DestinationRow(title: "Exports", detail: "A copy of everything you keep in Sure", systemImage: "archivebox")
            }
          }
          // A connected server is managed in Settings; only the way in is here.
          if !connection.isConfigured {
            MoreSection(title: "Sure") {
              Button {
                showSignIn()
              } label: {
                DestinationRow(
                  title: "Add your Sure server",
                  detail: hasSyncAccess
                    ? "Sign in to load every account in your household."
                    : "Needs a subscription. Apple Wallet stays free.",
                  systemImage: "server.rack"
                )
              }
              .accessibilityHint(hasSyncAccess ? "Opens Sure sign-in" : "Shows subscription options")
            }
          }
          if let settingsServices {
            MoreSection(title: "App") {
              NavigationLink {
                ConnectionSettingsView(services: settingsServices)
              } label: {
                DestinationRow(title: "Settings", detail: "Server, subscription and privacy", systemImage: "gearshape")
              }
              .accessibilityLabel("Settings")
            }
          }
        }
        .frame(maxWidth: 640, alignment: .leading)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, SureTheme.margin)
        .padding(.bottom, SureTheme.gap)
      }
      .screenBackground()
      .titleInPage("More")
    }
  }
}
