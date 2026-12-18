import SwiftUI

/// What the sync capsule means, opened by tapping it: why the data isn't the
/// latest, from when it is, and the one thing that fixes it.
struct SyncStatusSheet: View {
  var status: SyncStatus
  var retry: () async -> Void
  /// Opens Settings for a paused subscription, or sign-in.
  var fix: (SyncStatus) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var height: CGFloat = 260

  var body: some View {
    VStack(alignment: .leading, spacing: 24) {
      VStack(alignment: .leading, spacing: 8) {
        Text(title)
          .font(SureTheme.section)
          .foregroundStyle(SureTheme.text)
          .accessibilityAddTraits(.isHeader)
        Text(message)
          .font(SureTheme.body)
          .foregroundStyle(SureTheme.muted)
          .fixedSize(horizontal: false, vertical: true)
      }
      VStack(spacing: 10) {
        if let action {
          Button(action) {
            dismiss()
            if status.canRetry {
              Task { await retry() }
            } else {
              fix(status)
            }
          }
          .buttonStyle(SheetButtonStyle(fill: SureTheme.primary, ink: SureTheme.onPrimary))
        }
        Button("Close") { dismiss() }
          .buttonStyle(SheetButtonStyle(fill: SureTheme.raised, ink: SureTheme.text))
      }
    }
    .padding(24)
    .frame(maxWidth: .infinity, alignment: .leading)
    .sheetHeight($height)
  }

  private var title: LocalizedStringKey {
    switch status {
    case .current: "Up to date"
    case .downloadedBalance: "Downloaded net worth"
    case .offline: "You’re offline"
    case .behind: "Some data is older"
    case .paused: "Sync is paused"
    case .signInNeeded: "Sign in again"
    }
  }

  private var downloaded: String {
    guard let since = status.since else { return String(localized: "Showing what was downloaded earlier.") }
    let when = since.formatted(date: .abbreviated, time: .shortened)
    return String(localized: "Showing what was downloaded \(when).")
  }

  private var message: String {
    switch status {
    case .current:
      String(localized: "Everything shown is Sure’s latest.")
    case .downloadedBalance:
      downloaded
    case .offline:
      String(localized: "Couldn’t reach your Sure server.") + " " + downloaded
    case .behind:
      String(localized: "Your Sure server answered, but some data couldn’t be refreshed.") + " " + downloaded
    case .paused:
      String(localized: "Your contributions ended, so Sure isn’t syncing. Apple Wallet, your downloaded data and the local assistant stay.")
    case .signInNeeded:
      String(localized: "Your Sure server no longer accepts this sign-in. Downloaded data stays until you sign in.")
    }
  }

  private var action: LocalizedStringKey? {
    switch status {
    case .current, .downloadedBalance: nil
    case .offline, .behind: "Try again"
    case .paused: "Subscription"
    case .signInNeeded: "Sign in"
    }
  }
}
