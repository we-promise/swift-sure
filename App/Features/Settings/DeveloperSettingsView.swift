import SwiftUI

/// Tools for people building and testing the app: switches for what is not
/// released yet, starting over, and the keys built into this copy. Settings
/// shows the way in only in Debug and TestFlight builds.
struct DeveloperSettingsView: View {
  /// Nil where Wallet is not part of the build.
  var wallet: AppleCardConnectionStore? = nil
  var buildDetails: TelemetryBuildDetails
  @Environment(\.openURL) private var openURL
  @Environment(\.startOver) private var startOver
  @Environment(\.connectionTroubleshooting) private var troubleshooting
  @State private var confirmsStartingOver = false
  @State private var previewsSetup = false
  @AppStorage(WalletOnlyAccess.storageKey) private var walletOnlyIsOpen = false

  var body: some View {
    SettingsPage(title: "Developer") {
      MoreSection(title: "Early access") {
        SettingsToggleRow(
          title: "Wallet without a Sure server",
          detail: "Off, Apple Wallet reads “Soon” until a Sure server is connected",
          systemImage: "wallet.pass",
          isOn: $walletOnlyIsOpen
        )
        #if os(iOS)
        Button { previewsSetup = true } label: {
          DestinationRow(title: "Preview setup screen", detail: "The Importing step, on sample data", systemImage: "sparkles")
        }
        .accessibilityLabel("Preview setup screen")
        #endif
      }
      SettingsNote("Wallet access already given is not affected.")
      if let troubleshooting {
        MoreSection(title: "Connection") {
          if troubleshooting.hasDetails {
            Text(troubleshooting.details)
              .font(.footnote.monospaced())
              .foregroundStyle(SureTheme.text)
              .textSelection(.enabled)
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(.horizontal, 16)
              .padding(.vertical, 12)
              .accessibilityIdentifier("connection-details")
            ShareLink(item: troubleshooting.details) {
              DestinationRow(title: "Share details", detail: "To paste into a bug report", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Share connection details")
          } else {
            Text("No server check or sign-in since the app opened.")
              .font(SureTheme.body)
              .foregroundStyle(SureTheme.muted)
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(.horizontal, 16)
              .padding(.vertical, 12)
          }
        }
        SettingsNote("The last server check and sign-in since the app opened. Never the address, an email or a password.")
      }
      if startOver != nil {
        MoreSection(title: "Start over") {
          #if os(iOS)
          if wallet?.state == .authorized {
            Button {
              if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
            } label: {
              DestinationRow(title: "Turn off Wallet access", detail: "iOS keeps it until it is turned off in Settings. Do this first.", systemImage: "wallet.pass")
            }
            .accessibilityLabel("Turn off Wallet access")
            .accessibilityHint("Opens Sure in the Settings app")
          }
          #endif
          Button { confirmsStartingOver = true } label: { ResetRow() }
            .accessibilityLabel("Reset onboarding")
            .accessibilityHint("Asks before anything is erased")
        }
        SettingsNote("Signs out, erases everything Sure saved on this device, Wallet records included, and shows the welcome screens again. Your Sure server, Apple Wallet and your subscription are not changed.")
      }
      #if DEBUG
      MoreSection(title: "Build keys") {
        buildSetting("PostHog project token", value: buildDetails.postHogProjectToken,
          identifier: "posthog-build-token")
        buildSetting("Sentry DSN", value: buildDetails.sentryDSN?.absoluteString,
          identifier: "sentry-build-dsn")
      }
      SettingsNote("Built into this Debug build. Sending depends on the switches in Privacy.")
      #endif
    }
    #if os(iOS)
    .fullScreenCover(isPresented: $previewsSetup) {
      SetupImportPreview { previewsSetup = false }
    }
    #endif
    .sheet(isPresented: $confirmsStartingOver) {
      ConfirmSheet(
        title: "Start over?",
        message: wallet?.state == .authorized
          ? "This deletes Sure’s data on this device. It can’t be undone. Wallet access stays on until you turn it off in Settings."
          : "This deletes Sure’s data on this device. It can’t be undone.",
        action: "Erase and start over"
      ) {
        Task { await startOver?() }
      }
    }
  }

  #if DEBUG
  private func buildSetting(_ title: LocalizedStringKey, value: String?, identifier: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title)
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
      Text(value ?? String(localized: "Not configured"))
        .font(.footnote.monospaced())
        .foregroundStyle(value == nil ? SureTheme.muted : SureTheme.text)
        .textSelection(.enabled)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier(identifier)
  }
  #endif
}

/// The erase row: it acts where it stands, so it has no chevron.
private struct ResetRow: View {
  var body: some View {
    HStack(spacing: 12) {
      SureSymbol("arrow.counterclockwise")
        .foregroundStyle(SureTheme.muted)
        .frame(width: 40, height: 40)
        .background(SureTheme.raised, in: .circle)
        .accessibilityHidden(true)
      Text("Reset onboarding")
        .font(SureTheme.body)
        .foregroundStyle(SureTheme.negative)
      Spacer(minLength: 8)
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(minHeight: 68)
    .contentShape(.rect)
  }
}
