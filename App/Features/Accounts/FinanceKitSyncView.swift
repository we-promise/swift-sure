import SwiftUI
import SureKit

#if FINANCEKIT_ENABLED
struct FinanceKitSyncView: View {
  @Bindable var sync: FinanceKitSyncStore
  var wallet: AppleCardConnectionStore
  var hasSyncAccess: Bool
  @State private var review: WalletSharingReview?
  @State private var selection: Set<UUID> = []
  @State private var reviewExpired = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        Text("Wallet sync preview")
          .font(SureTheme.section)
          .accessibilityAddTraits(.isHeader)
        if let destination = sync.destination {
          Text(verbatim: destination.absoluteString)
            .font(SureTheme.bodyStrong)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel("Wallet destination, \(destination.absoluteString)")
        }
        if sync.canStop { withdrawal }
        if !sync.needsDisconnectRetry {
          if !sync.canStop && (!hasSyncAccess || wallet.state != .authorized) {
            Text("Wallet uploads are off on this device.")
          } else if !hasSyncAccess {
            Text("Sync is paused. You can still stop sharing on this device.")
          } else if wallet.state != .authorized {
            Text("Wallet access is needed to sync. You can still stop sharing on this device.")
          } else if sync.hasPublisher && sync.approval == nil {
            Text("This sync needs a new review. Stop sharing, then choose which accounts to send.")
          } else {
            controls
          }
        }
        if case .failed(let message) = sync.state { Notice(message) }
        if reviewExpired { Notice("Your accounts or server changed. Review them again before sharing.") }
      }
      .font(SureTheme.body)
      .foregroundStyle(SureTheme.text)
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(SureTheme.margin)
    }
    .screenBackground()
    .navigationTitle("Wallet sync")
    .sheet(item: $review) { snapshot in
      ScrollView {
        VStack(alignment: .leading, spacing: SureTheme.gap) {
          Text("Share Wallet accounts?")
            .font(SureTheme.title)
            .accessibilityAddTraits(.isHeader)
          WalletSharingChoices(review: snapshot, selected: $selection)
          Button(snapshot.destination.isPublicDemo ? "Share with the public demo" : "Share selected accounts") { share(snapshot) }
            .buttonStyle(SheetButtonStyle(fill: SureTheme.primary, ink: SureTheme.onPrimary))
            .disabled(selection.isEmpty || sync.isBusy || !hasSyncAccess || wallet.state != .authorized)
          Button("Cancel") { review = nil }
            .buttonStyle(SheetButtonStyle(fill: SureTheme.raised, ink: SureTheme.text))
        }
        .padding(24)
      }
      .screenBackground()
    }
    .sheet(isPresented: $sync.showsConsentWithdrawalConfirmation) {
      ConfirmSheet(
        title: "Stop Wallet sync?",
        message: "This stops uploads on this device. Transactions already sent stay on Sure. This app can’t delete them from the server.",
        action: "Stop sharing"
      ) { Task { await sync.stopKeepingHistory() } }
    }
    .task {
      await wallet.refresh()
      if hasSyncAccess && wallet.state == .authorized { await sync.refresh() }
      else { await sync.restoreControls() }
    }
  }

  private var withdrawal: some View {
    VStack(alignment: .leading, spacing: 10) {
      if sync.needsDisconnectRetry {
        Text("Uploads are stopped on this device. Reconnect to finish disconnecting from Sure.")
        Button("Retry disconnect") { Task { await sync.stopKeepingHistory() } }
          .buttonStyle(SheetButtonStyle(fill: SureTheme.raised, ink: SureTheme.text))
          .disabled(sync.isStopping)
      } else {
        if let approval = sync.approval {
          let ids = approval.consent.selectedSourceAccountIDs
          let names = wallet.accounts.filter { ids.contains($0.id) }.map(\.name)
          if names.count == ids.count {
            Text(verbatim: names.joined(separator: ", ")).font(SureTheme.bodyStrong)
          }
          Text("To change the accounts, stop sharing and review a new selection.")
            .font(SureTheme.small).foregroundStyle(SureTheme.muted)
        }
        Button("Stop Wallet sync", role: .destructive) { sync.requestStop() }
          .buttonStyle(SheetButtonStyle(fill: SureTheme.raised, ink: SureTheme.negative))
          .disabled(sync.isStopping)
      }
    }
  }

  @ViewBuilder private var controls: some View {
    switch sync.state {
    case .active, .syncing, .importing: activeControls
    case .enrolling:
      Text("Enabling Wallet sync…")
        .accessibilityIdentifier("wallet-sync-enrollment-progress")
    case .repairRequired:
      Text("Repair required").font(SureTheme.bodyStrong)
      if let message = sync.rejectionMessage {
        Text(message)
          .accessibilityIdentifier("wallet-sync-batch-rejection")
          .textSelection(.enabled)
      }
      Button("Repair Wallet sync") { Task { await sync.repair() } }
        .buttonStyle(SheetButtonStyle(fill: SureTheme.raised, ink: SureTheme.text))
        .disabled(sync.isBusy)
    default:
      if sync.state == .unavailable {
        if sync.unavailableReason == .subscriptionMissing {
          Text("Wallet sync needs an active Sure subscription on this device.")
        } else {
          Text("Wallet sync is unavailable right now. Try again later.")
        }
      }
      if sync.hasPublisher {
        Button("Retry") { Task { await sync.refresh() } }
          .buttonStyle(SheetButtonStyle(fill: SureTheme.raised, ink: SureTheme.text))
      } else {
        Text("Choose which accounts to share with your Sure family. Nothing is sent until you confirm.")
        Button("Review Wallet accounts") {
          selection.removeAll()
          review = sync.review(accounts: wallet.accounts)
          reviewExpired = review == nil
        }
        .buttonStyle(SheetButtonStyle(fill: SureTheme.primary, ink: SureTheme.onPrimary))
        .disabled(sync.isBusy || wallet.accounts.isEmpty)
      }
    }
    ForEach(sync.conflicts) { conflict in
      VStack(alignment: .leading, spacing: 12) {
        Text(conflict.kind.replacingOccurrences(of: "_", with: " ")).font(SureTheme.bodyStrong)
        Button("Keep Sure version") { Task { await sync.resolve(conflict, keepingSure: true) } }
        Button("Repair from Wallet") { Task { await sync.resolve(conflict, keepingSure: false) } }
      }
      .buttonStyle(SheetButtonStyle(fill: SureTheme.raised, ink: SureTheme.text))
    }
  }

  @ViewBuilder private var activeControls: some View {
    switch sync.state {
    case .syncing: Text("Sending Wallet changes…")
    case .importing: Text("Sure has your changes and is still importing them.")
    default: Text("Sync active")
    }
    Button("Sync now") { Task { await sync.sync() } }
      .buttonStyle(SheetButtonStyle(fill: SureTheme.primary, ink: SureTheme.onPrimary))
      .disabled(sync.isBusy || sync.state == .importing)
    // Sure accepting a capture and importing it are separate events.
    timestamp("Last accepted by Sure", sync.health?.lastAcceptedAt)
    timestamp("Last imported into your family", sync.health?.lastImportedAt)
    Button("Renew publisher credential") { Task { await sync.renew() } }
      .buttonStyle(SheetButtonStyle(fill: SureTheme.raised, ink: SureTheme.text))
      .disabled(sync.isBusy)
  }

  private func timestamp(_ label: LocalizedStringKey, _ value: Date?) -> some View {
    LabeledContent(label, value: value?.formatted() ?? "Not yet")
  }

  private func share(_ snapshot: WalletSharingReview) {
    review = nil
    guard hasSyncAccess, wallet.state == .authorized,
          let accounts = snapshot.selection(selection, from: wallet.accounts),
          sync.approve(snapshot, selected: selection, accounts: wallet.accounts) else {
      reviewExpired = true
      return
    }
    Task { await sync.enroll(accounts: accounts) }
  }
}
#endif
