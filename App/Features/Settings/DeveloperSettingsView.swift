import SwiftUI

/// Tools for people building and testing the app: switches for what is not
/// released yet, the last connection checks, and the keys built into this
/// copy. Settings shows the way in only in Debug and TestFlight builds.
/// Starting over is Log Out, which brings first run back.
struct DeveloperSettingsView: View {
  var buildDetails: TelemetryBuildDetails
  @Environment(\.connectionTroubleshooting) private var troubleshooting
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
