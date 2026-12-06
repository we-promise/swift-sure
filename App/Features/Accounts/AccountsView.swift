import SwiftUI

struct AccountsView: View {
  @Environment(\.scenePhase) private var scenePhase
  @AppStorage(WalletOnlyAccess.storageKey) private var walletOnlyIsOpen = false
  var data: FinanceDataStore
  var hasSyncAccess: Bool
  var appleCardConnection: AppleCardConnectionStore
  var transactionHistoryStoreFactory: TransactionHistoryStoreFactory
  var localTransactionHistoryStoreFactory: TransactionHistoryStoreFactory
  /// Sends Wallet's accounts to the Sure server; nil where that is not built.
  var walletSync: FinanceKitSyncStore? = nil
  /// When each bank feed last synced, to date the accounts it feeds; nil
  /// without a Sure server. The list itself is in Settings.
  var bankConnections: BankConnectionsStore? = nil

  private var listing: AccountsListing {
    AccountsListing(
      local: appleCardConnection.accounts(
        excludingSyncedSourceIDs: Set(data.accounts.compactMap(\.walletSourceAccountID))
      ),
      sure: data.accounts,
      connections: BankConnectionMatch.connections(
        for: data.accounts.map { account in
          // Wallet's own accounts reach Sure from this app, not from a bank feed.
          .init(id: account.id, institution: account.walletSourceAccountID == nil ? account.institution : nil)
        },
        from: bankConnections?.connections ?? []
      )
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
    .titleInPage()
    .task(id: scenePhase) {
      guard scenePhase == .active else { return }
      await appleCardConnection.refresh()
      if data.state == .idle { await data.refresh() }
    }
    .task(id: scenePhase) {
      guard scenePhase == .active, let bankConnections else { return }
      await bankConnections.load()
    }
  }

  @ViewBuilder
  private var content: some View {
    let listing = listing
    ForEach(listing.sections) { section in
      sectionView(section)
    }
    if showsWalletRow { walletRow }
    walletSyncRow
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
        Text("From Apple Wallet. Stays on this iPhone unless you turn on Wallet sync below.")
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

  /// Wallet sync lives with the accounts it sends.
  @ViewBuilder
  private var walletSyncRow: some View {
    #if os(iOS) && FINANCEKIT_ENABLED
    if let walletSync, hasSyncAccess, appleCardConnection.state == .authorized {
      NavigationLink {
        FinanceKitSyncView(sync: walletSync, wallet: appleCardConnection)
      } label: {
        DestinationRow(
          title: "Wallet sync",
          detail: "Send Apple Wallet accounts to your Sure server",
          systemImage: "arrow.triangle.2.circlepath"
        )
      }
      .buttonStyle(RowButtonStyle())
      .rowGroup()
    }
    #endif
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

  /// Wallet with no Sure server behind it is held back until it is ready.
  /// Access already given is left alone, and a connected server lifts it.
  private var walletIsComingSoon: Bool {
    guard !walletOnlyIsOpen, appleCardConnection.state != .authorized else { return false }
    if case .loaded = data.state { return false }
    return true
  }

  @ViewBuilder
  private var walletAction: some View {
    if appleCardConnection.state == .authorized {
      EmptyView()
    } else if walletIsComingSoon {
      Text("Soon")
        .font(SureTheme.smallStrong)
        .foregroundStyle(SureTheme.muted)
        .padding(.horizontal, 12)
        .frame(minHeight: 32)
        .background(SureTheme.raised, in: Capsule())
        .accessibilityHidden(true)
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
    if walletIsComingSoon { return String(localized: "Wallet on its own is coming soon. Connect a Sure server to use Wallet today.") }
    return switch appleCardConnection.state {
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
      LoadingLines(count: 4, label: "Loading accounts…", style: .rows)
        .cardSurface()
    case .failed where !hasSyncAccess:
      SureServerRow(hasSyncAccess: hasSyncAccess)
    case .needsConnection:
      SureServerRow(hasSyncAccess: hasSyncAccess)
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
}
