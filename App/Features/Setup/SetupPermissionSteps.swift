import SwiftUI

/// The system grant only lets this device read Wallet.
struct SetupWalletStep: View {
  @Environment(\.openURL) private var openURL
  var store: SetupStore

  var body: some View {
    SetupStepScaffold(
      title: "Apple Wallet",
      detail: detail,
      artwork: { SetupWalletArtwork() },
      content: { EmptyView() },
      actions: {
        if store.walletAccess == .off {
          SetupPrimaryButton(title: "Open Settings", action: openSettings)
        } else {
          SetupPrimaryButton(title: "Review Wallet accounts", isBusy: store.isBusy) { Task { await store.allowWallet() } }
            .disabled(store.isBusy)
        }
        SetupQuietButton(title: "Not now", action: store.skipWallet).disabled(store.isBusy)
      }
    )
  }

  private var detail: LocalizedStringKey {
    switch store.walletAccess {
    case .notAsked:
      "Let Sure read Wallet on this device. You’ll choose what to send to your server next."
    case .allowed:
      "This iPhone already lets Sure read Wallet. Choose what to share with your server on the next screen."
    case .off:
      "Wallet access is turned off for Sure on this iPhone. Apple only asks once, so turn it on in Settings, then come back."
    }
  }

  private func openSettings() {
    if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
  }
}

struct SetupWalletCheckStep: View {
  var store: SetupStore
  @State private var selected: Set<UUID> = []

  var body: some View {
    if let review = store.walletReview {
      SetupStepScaffold(
        title: "Share Wallet accounts?",
        detail: "Wallet sync preview. Choose the accounts to send.",
        content: { WalletSharingChoices(review: review, selected: $selected) },
        actions: {
          SetupPrimaryButton(title: review.destination.isPublicDemo ? "Share with the public demo" : "Share selected accounts") {
            store.shareWallet(selected)
          }
            .disabled(selected.isEmpty)
          SetupQuietButton(title: "Continue without sharing", action: store.skipWalletSharing)
        }
      )
    } else {
      SetupStepScaffold(
        title: "Apple Wallet didn’t connect.",
        detail: failure,
        content: { EmptyView() },
        actions: {
          SetupPrimaryButton(title: "Try again", action: store.retryWallet)
          SetupQuietButton(title: "Continue without Wallet", action: store.skipWalletSharing)
        }
      )
    }
  }

  private var failure: LocalizedStringKey {
    switch store.walletAccess {
    case .allowed: "No accounts are ready to share. Check Wallet access or manage existing sync in Accounts."
    case .off: "Wallet access is turned off for Sure in Settings."
    case .notAsked: "Apple’s request was closed before it finished."
    }
  }
}

/// Alerts for the insights that cannot wait.
struct SetupNotificationsStep: View {
  var store: SetupStore

  var body: some View {
    SetupStepScaffold(
      title: "Stay informed",
      detail: "Sure can notify you when a bill goes up unexpectedly.",
      artwork: { SetupNotificationArtwork() },
      content: { EmptyView() },
      actions: {
        SetupPrimaryButton(title: "Turn on alerts", isBusy: store.isBusy) { Task { await store.allowNotifications() } }
          .disabled(store.isBusy)
        SetupQuietButton(title: "Not now", action: store.skipNotifications).disabled(store.isBusy)
      }
    )
  }
}

/// A sample alert as it would land on the lock screen.
struct SetupNotificationArtwork: View {
  var body: some View {
    VStack(spacing: 10) {
      banner(opacity: 0.05).scaleEffect(0.9).offset(y: 22)
      HStack(alignment: .top, spacing: 12) {
        Image("SureLogo")
          .resizable()
          .scaledToFit()
          .frame(width: 38, height: 38)
          .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        VStack(alignment: .leading, spacing: 2) {
          HStack {
            Text(verbatim: "Sure").font(SureTheme.smallStrong)
            Spacer()
            Text("now").font(SureTheme.small).foregroundStyle(SetupPalette.ink.opacity(0.5))
          }
          Text("Your internet bill is up $18 this month.")
            .font(SureTheme.small)
            .foregroundStyle(SetupPalette.ink.opacity(0.85))
        }
      }
      .padding(14)
      .background(SetupPalette.notification, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
      .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(SetupPalette.ink.opacity(0.14)) }
    }
    .foregroundStyle(SetupPalette.ink)
    .frame(maxWidth: 340)
    .frame(height: 210, alignment: .bottom)
    .accessibilityHidden(true)
  }

  private func banner(opacity: Double) -> some View {
    RoundedRectangle(cornerRadius: 22, style: .continuous)
      .fill(SetupPalette.ink.opacity(opacity))
      .frame(height: 56)
  }
}
