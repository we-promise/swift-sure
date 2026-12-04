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
          Text("More")
            .font(SureTheme.title)
            .foregroundStyle(SureTheme.text)
            .accessibilityAddTraits(.isHeader)
          MoreSection(title: "Money") {
            NavigationLink {
              accounts
            } label: {
              DestinationRow(title: "Accounts", detail: "Balances and Apple Wallet", systemImage: "building.columns")
            }
          }
          MoreSection(title: "Sure") {
            if connection.isConfigured {
              Button {
                showConnectionSettings()
              } label: {
                DestinationRow(title: "Sure server", detail: "Connected. Change or sign out.", systemImage: "server.rack")
              }
            } else {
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
              DestinationRow(title: "Settings", detail: "Subscription, privacy and diagnostics", systemImage: "gearshape")
            }
          }
        }
        .frame(maxWidth: 640, alignment: .leading)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, SureTheme.margin)
        .padding(.bottom, SureTheme.gap)
      }
      .screenBackground()
      .navigationTitle("")
      #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
      #endif
    }
  }
}
