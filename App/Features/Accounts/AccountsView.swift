import SwiftUI

struct AccountsView: View {
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.showConnectionSettings) private var showConnectionSettings
  @Environment(\.showSignIn) private var showSignIn
  var data: FinanceDataStore
  var hasSyncAccess: Bool
  var appleCardConnection: AppleCardConnectionStore
  var transactionHistoryStoreFactory: TransactionHistoryStoreFactory
  var localTransactionHistoryStoreFactory: TransactionHistoryStoreFactory

  private var listing: AccountsListing {
    AccountsListing(
      local: appleCardConnection.accounts(
        excludingSyncedSourceIDs: Set(data.accounts.compactMap(\.walletSourceAccountID))
      ),
      sure: data.accounts
    )
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        Text("Accounts")
          .font(SureTheme.title)
          .foregroundStyle(SureTheme.text)
          .accessibilityAddTraits(.isHeader)
        content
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
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button("Settings", systemImage: "gearshape") {
          showConnectionSettings()
        }
        .accessibilityHint("Manage your Sure connection")
      }
    }
    .task(id: scenePhase) {
      guard scenePhase == .active else { return }
      await appleCardConnection.refresh()
      if data.state == .idle { await data.refresh() }
    }
  }

  @ViewBuilder
  private var content: some View {
    let listing = listing
    ForEach(listing.sections) { section in
      sectionView(section)
    }
    if showsWalletRow { walletRow }
    status(isEmpty: listing.sections.isEmpty)
  }

  // MARK: Groups

  private func sectionView(_ section: AccountsListing.Section) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .firstTextBaseline) {
        Text(title(for: section.kind))
          .font(SureTheme.section)
          .foregroundStyle(SureTheme.text)
        Spacer()
        if let total = section.total {
          Text(FinanceFormatters.currency(total))
            .font(SureTheme.body)
            .monospacedDigit()
            .foregroundStyle(SureTheme.muted)
        }
      }
      .padding(.horizontal, 4)
      .padding(.top, 8)
      // Read as one heading, so the total is never an amount on its own.
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(.isHeader)
      VStack(spacing: 0) {
        ForEach(Array(section.rows.enumerated()), id: \.element.id) { index, row in
          if index > 0 { RowRule(inset: .tile) }
          link(for: row)
        }
      }
      .rowGroup()
      if section.kind == .onDevice {
        Text("From Apple Wallet. Stays on this iPhone unless you turn on Wallet sync to Sure.")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .padding(.horizontal, 4)
      }
    }
  }

  private func title(for kind: AccountsListing.Section.Kind) -> LocalizedStringKey {
    switch kind {
    case .onDevice: "On this iPhone"
    case .sure(.cash): "Cash"
    case .sure(.investment): "Investments"
    case .sure(.property): "Property"
    case .sure(.credit): "Credit cards"
    }
  }

  private func link(for row: AccountsListing.Row) -> some View {
    let factory = row.source == .wallet ? localTransactionHistoryStoreFactory : transactionHistoryStoreFactory
    return NavigationLink {
      TransactionsView(store: factory.makeStore(for: .account(id: row.id, name: row.name)), account: row)
    } label: {
      AccountRow(row: row)
    }
    .buttonStyle(RowButtonStyle())
    .accessibilityHint(row.source == .wallet
      ? "Shows on-device transactions from the last 31 days"
      : "Shows transactions from the last 31 days")
  }

  // MARK: Apple Wallet

  /// Wallet gets its own row until it has accounts to list.
  private var showsWalletRow: Bool {
    guard appleCardConnection.isAvailable else { return false }
    return appleCardConnection.state != .authorized || appleCardConnection.accounts.isEmpty
  }

  private var walletRow: some View {
    HStack(spacing: 12) {
      Image("AppleWallet")
        .resizable()
        .scaledToFit()
        .frame(width: 40, height: 40)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text("Apple Wallet")
          .font(SureTheme.body)
          .foregroundStyle(SureTheme.text)
        Text(walletDetail)
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 8)
      walletAction
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(minHeight: 68)
    .rowGroup()
  }

  @ViewBuilder
  private var walletAction: some View {
    if appleCardConnection.state == .authorized {
      EmptyView()
    } else if case .failed = appleCardConnection.state {
      Button("Try again") {
        Task { await appleCardConnection.refresh() }
      }
      .buttonStyle(PillButtonStyle())
    } else {
      Button("Allow") {
        Task { await appleCardConnection.connect() }
      }
      .buttonStyle(PillButtonStyle())
      .disabled(
        appleCardConnection.state == .checking
          || appleCardConnection.state == .connecting
          || appleCardConnection.state == .unavailable
      )
      .accessibilityLabel("Allow Apple Wallet financial data access")
      .accessibilityHint("Requests permission to access financial data in Apple Wallet")
    }
  }

  private var walletDetail: String {
    switch appleCardConnection.state {
    case .idle, .checking: String(localized: "Checking availability…")
    case .ready: String(localized: "Show eligible accounts from Wallet on this device.")
    case .connecting: String(localized: "Waiting for Wallet permission…")
    case .authorized: String(localized: "No accounts are currently shared. Update access in Settings.")
    case .denied: String(localized: "Access is off. You can enable Finance access in Settings.")
    case .failed(let message): message
    case .unavailable: String(localized: "Unavailable on this device.")
    }
  }

  // MARK: Sure

  @ViewBuilder
  private func status(isEmpty: Bool) -> some View {
    switch data.state {
    case .idle, .loading:
      LoadingLines(count: 4, label: "Loading accounts…")
        .cardSurface()
    case .failed where !hasSyncAccess:
      sureRow
    case .needsConnection:
      sureRow
    case .failed(let message):
      Notice(message, retry: { await data.refresh() })
    case .loaded:
      if let message = data.accountsError, data.accounts.isEmpty {
        Notice(message, retry: { await data.refresh() })
      } else if data.accountsError != nil {
        Notice("Accounts couldn’t be refreshed. Showing the last loaded data.", kind: .warning)
      } else if isEmpty, !showsWalletRow {
        Text("No accounts yet.")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .frame(maxWidth: .infinity, alignment: .leading)
          .cardSurface()
      }
    }
  }

  /// The way in to a Sure server, as one row instead of a full-screen prompt.
  private var sureRow: some View {
    Button {
      showSignIn()
    } label: {
      HStack(spacing: 12) {
        Image("SureLogo")
          .resizable()
          .scaledToFit()
          .frame(width: 40, height: 40)
          .clipShape(.rect(cornerRadius: SureTheme.tileRadius))
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text(hasSyncAccess ? "Connect your Sure account" : "Add your Sure server")
            .font(SureTheme.body)
            .foregroundStyle(SureTheme.text)
          Text(hasSyncAccess
            ? "Sign in to load every account in your household."
            : "Needs a subscription. Apple Wallet stays free.")
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
        }
        Spacer(minLength: 8)
        DisclosureChevron()
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .frame(minHeight: 68)
      .contentShape(.rect)
    }
    .buttonStyle(RowButtonStyle())
    .rowGroup()
    .accessibilityHint(hasSyncAccess ? "Opens Sure sign-in" : "Shows subscription options")
  }
}
