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

  @State private var selection: Destination?
  // Reset nested navigation only when the user switches sidebar destinations.
  @State private var sidebarRoot: Destination?

  private enum Destination: Hashable {
    case accounts, receipts, bills, investments, rules, sync, tags, transfers, imports, exports, settings
  }

  var body: some View {
    AdaptivePage { columns in
      HStack(spacing: 0) {
        if columns.isSplit {
          menu(split: true)
            .padding(.top, columns.width >= 760 ? 24 : 0)
            .frame(width: columns.sidebarWidth)
          Divider()
        }
        NavigationStack {
          menu(split: false)
            .titleInPage("More")
            .navigationDestination(item: $selection) { route in
              destination(route)
                .navigationBarBackButtonHidden(columns.isSplit)
            }
        }
        .id(sidebarRoot)
        .onChange(of: columns.isSplit, initial: true) { _, wide in
          if wide && selection == nil { selection = .accounts }
        }
      }
      .frame(maxWidth: columns.isSplit ? columns.pageWidth : .infinity)
    }
  }

  @ViewBuilder
  private func destination(_ route: Destination) -> some View {
    switch route {
    case .settings:
      if let settingsServices { ConnectionSettingsView(services: settingsServices) }
    case .accounts:
      accounts
    case .receipts:
      if let receipts { ReceiptsView(store: receipts) }
    case .bills:
      BillsView(hasSyncAccess: hasSyncAccess)
    case .investments:
      InvestmentsView(hasSyncAccess: hasSyncAccess)
    case .rules:
      RulesView(hasSyncAccess: hasSyncAccess)
    case .sync:
      if let syncStatus { SyncStatusView(store: syncStatus, bankConnections: accounts.bankConnections) }
    case .tags:
      TagsView(hasSyncAccess: hasSyncAccess)
    case .transfers:
      TransfersView(hasSyncAccess: hasSyncAccess)
    case .imports:
      ImportsView(hasSyncAccess: hasSyncAccess)
    case .exports:
      ExportsView(hasSyncAccess: hasSyncAccess)
    }
  }

  private func link<Label: View>(
    _ route: Destination, split: Bool, @ViewBuilder label: () -> Label
  ) -> some View {
    let selected = split && (selection ?? .accounts) == route
    return Button {
      if split && selection != route { sidebarRoot = route }
      selection = route
    } label: {
      label().background(selected ? SureTheme.track : Color.clear)
    }
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  private func menu(split: Bool) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        if split {
          Text("More")
            .font(SureTheme.title)
            .foregroundStyle(SureTheme.text)
            .accessibilityAddTraits(.isHeader)
        } else {
          PageTitle("More")
        }
        MoreSection(title: "Money") {
          link(.accounts, split: split) {
            DestinationRow(title: "Accounts", detail: "Balances and Apple Wallet", systemImage: "building.columns", sidebar: split)
          }
          if let receipts {
            link(.receipts, split: split) {
              DestinationRow(title: "Receipts", detail: "Scans, photos and PDFs", systemImage: "tray",
                badge: receipts.reviewCount, sidebar: split)
                .accessibilityValue(receipts.reviewCount > 0 ? Text("\(receipts.reviewCount) to review") : Text(""))
            }
          }
          link(.bills, split: split) {
            DestinationRow(title: "Bills", detail: "What is due and what repeats", systemImage: "calendar", sidebar: split)
          }
          link(.investments, split: split) {
            DestinationRow(title: "Investments", detail: "Holdings, trades and prices", systemImage: "chart.line.uptrend.xyaxis", sidebar: split)
          }
          link(.rules, split: split) {
            DestinationRow(title: "Rules", detail: "What Sure does to new transactions", systemImage: "arrow.triangle.branch", sidebar: split)
          }
          // Only Sure syncs, so the row is there only with a Sure server.
          if syncStatus != nil {
            link(.sync, split: split) {
              DestinationRow(title: "Sync status", detail: "When Sure last fetched fresh data", systemImage: "arrow.triangle.2.circlepath", sidebar: split)
            }
          }
          link(.tags, split: split) {
            DestinationRow(title: "Tags", detail: "Your own labels for transactions", systemImage: "tag", sidebar: split)
          }
          link(.transfers, split: split) {
            DestinationRow(title: "Transfers", detail: "Money moved between your accounts", systemImage: "arrow.left.arrow.right", sidebar: split)
          }
        }
        MoreSection(title: "Your data") {
          link(.imports, split: split) {
            DestinationRow(title: "Imports", detail: "Bring a file of transactions into Sure", systemImage: "square.and.arrow.down", sidebar: split)
          }
          link(.exports, split: split) {
            DestinationRow(title: "Exports", detail: "A copy of everything you keep in Sure", systemImage: "archivebox", sidebar: split)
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
                systemImage: "server.rack", sidebar: split
              )
            }
            .accessibilityHint(hasSyncAccess ? "Opens Sure sign-in" : "Shows subscription options")
          }
        }
        if settingsServices != nil {
          MoreSection(title: "App") {
            link(.settings, split: split) {
              DestinationRow(title: "Settings", detail: "Server, subscription and privacy", systemImage: "gearshape", sidebar: split)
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
  }
}
