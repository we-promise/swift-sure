import SwiftUI

/// Apple Wallet with a server: allowing it here means its accounts and
/// transactions are sent to Sure. One step, one decision. iOS asks only the
/// first time, so the step says so when the answer already exists.
struct SetupWalletStep: View {
  @Environment(\.openURL) private var openURL
  var store: SetupStore

  var body: some View {
    SetupStepScaffold(
      title: "Bring in Apple Wallet.",
      detail: detail,
      artwork: { SetupWalletArtwork() },
      content: { EmptyView() },
      actions: {
        if store.walletAccess == .off {
          SetupPrimaryButton(title: "Open Settings", action: openSettings)
        } else {
          SetupPrimaryButton(title: "Sync Apple Wallet", isBusy: store.isBusy) { Task { await store.allowWallet() } }
            .disabled(store.isBusy)
        }
        SetupQuietButton(title: "Not now", action: store.skipWallet).disabled(store.isBusy)
      }
    )
  }

  private var detail: LocalizedStringKey {
    switch store.walletAccess {
    case .notAsked:
      "Apple Card, Cash and Savings sync to your Sure server, where your Sure family can see them."
    case .allowed:
      "Apple Card, Cash and Savings sync to your Sure server, where your Sure family can see them. This iPhone already lets Sure read Wallet, so Apple won’t ask again."
    case .off:
      "Wallet access is turned off for Sure on this iPhone. Apple only asks once, so turn it on in Settings, then come back."
    }
  }

  private func openSettings() {
    #if os(iOS)
    if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
    #endif
  }
}

/// Straight after the Wallet step: proof that access works, by listing the
/// accounts Sure can read, or what went wrong and another go.
struct SetupWalletCheckStep: View {
  var store: SetupStore

  private var accounts: [String] { store.walletAccounts }

  var body: some View {
    if accounts.isEmpty {
      SetupStepScaffold(
        title: "Apple Wallet didn’t connect.",
        detail: failure,
        content: { EmptyView() },
        actions: {
          SetupPrimaryButton(title: "Try again", action: store.retryWallet)
          SetupQuietButton(title: "Continue without Wallet", action: store.confirmWallet)
        }
      )
    } else {
      SetupStepScaffold(
        title: "Apple Wallet is connected.",
        detail: "Sure can read these accounts and will sync them to your server.",
        content: {
          VStack(spacing: 0) {
            ForEach(Array(accounts.enumerated()), id: \.offset) { index, name in
              if index > 0 {
                Rectangle().fill(SetupPalette.ink.opacity(0.08)).frame(height: 1).padding(.leading, 60)
              }
              HStack(spacing: 14) {
                Image(systemName: "checkmark")
                  .font(.system(size: 14, weight: .bold))
                  .foregroundStyle(FirstRunPalette.chartInk)
                  .frame(width: 32, height: 32)
                  .background(FirstRunPalette.bright, in: Circle())
                  .accessibilityHidden(true)
                Text(verbatim: name).font(SureTheme.body)
                Spacer(minLength: 0)
              }
              .padding(.horizontal, 16)
              .frame(minHeight: 60)
            }
          }
          .background(SetupPalette.ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
          .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(SetupPalette.ink.opacity(0.1)) }
        },
        actions: { SetupPrimaryButton(title: "Continue", action: store.confirmWallet) }
      )
    }
  }

  private var failure: LocalizedStringKey {
    switch store.walletAccess {
    case .allowed: "Sure has access, but no Wallet accounts were shared. Share at least one account to sync it."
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
      title: "Hear about what matters.",
      detail: "Sure alerts you to urgent insights only, like a bill that jumped.",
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

/// Three cards fanned like a wallet, in Sure's greens.
struct SetupWalletArtwork: View {
  var body: some View {
    ZStack {
      card([Color(white: 0.2), Color(white: 0.11)]).rotationEffect(.degrees(-13)).offset(x: -34, y: 10)
      card([FirstRunPalette.glow, Color(white: 0.08)]).rotationEffect(.degrees(-3)).offset(y: -4)
      card([FirstRunPalette.bright, FirstRunPalette.greenDark])
        .overlay(alignment: .topLeading) {
          Image(systemName: "wallet.bifold.fill")
            .font(.system(size: 20, weight: .semibold))
            .foregroundStyle(.white.opacity(0.92))
            .padding(16)
        }
        .rotationEffect(.degrees(8))
        .offset(x: 34, y: 14)
    }
    .frame(height: 210)
    .accessibilityHidden(true)
  }

  private func card(_ colors: [Color]) -> some View {
    RoundedRectangle(cornerRadius: 18, style: .continuous)
      .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
      .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.14)) }
      .frame(width: 200, height: 126)
      .shadow(color: .black.opacity(0.3), radius: 18, y: 10)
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
      .background(SetupPalette.ink.opacity(0.1), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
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
