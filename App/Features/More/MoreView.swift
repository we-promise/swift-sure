import SwiftUI

/// The More tab: every screen that has no tab of its own, named and grouped
/// in plain view.
struct MoreView: View {
  @Environment(\.showConnectionSettings) private var showConnectionSettings
  @Environment(\.showSignIn) private var showSignIn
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
            NavigationLink {
              BillsView(hasSyncAccess: hasSyncAccess)
            } label: {
              DestinationRow(title: "Bills", detail: "What is due and what repeats", systemImage: "calendar")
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
          MoreSection(title: "App") {
            Button {
              showConnectionSettings()
            } label: {
              DestinationRow(title: "Settings", detail: "Sure server, subscription and privacy", systemImage: "gearshape")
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
