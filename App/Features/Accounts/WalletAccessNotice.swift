import SwiftUI

/// Home's warning that Apple Wallet stopped working after it had been set
/// up, with the one place to put it right.
struct WalletAccessNotice: View {
  @Environment(\.openURL) private var openURL
  @Environment(\.showConnectionSettings) private var showConnectionSettings
  var problem: WalletAccessCheck.Problem
  /// The person no longer wants Wallet in Sure; stop warning about it.
  var stopUsingWallet: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Notice(message, kind: .warning)
      HStack(spacing: 20) {
        Button(fixTitle, action: fix)
          .font(SureTheme.smallStrong)
          .foregroundStyle(SureTheme.text)
        if problem != .syncStopped {
          Button("Stop using Wallet", action: stopUsingWallet)
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
        }
      }
      .buttonStyle(.plain)
      .frame(minHeight: 44)
      .padding(.horizontal, 4)
    }
    .padding(SureTheme.cardPadding)
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardSurface()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("wallet-access-notice")
  }

  private var message: String {
    switch problem {
    case .turnedOff:
      String(localized: "Sure can no longer read Apple Wallet. Turn Wallet back on for Sure in Settings to keep Apple Card, Cash and Savings up to date.")
    case .accountsGone:
      String(localized: "Apple Wallet is on, but no accounts are shared with Sure any more.")
    case .unreadable:
      String(localized: "Apple Wallet couldn’t be read. Its balances may be out of date.")
    case .syncStopped:
      String(localized: "Apple Wallet has stopped syncing to your Sure server.")
    }
  }

  private var fixTitle: LocalizedStringKey {
    problem == .syncStopped ? "Review Wallet sync" : "Open Settings"
  }

  private func fix() {
    if problem == .syncStopped {
      showConnectionSettings()
      return
    }
    #if os(iOS)
    if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
    #endif
  }
}
