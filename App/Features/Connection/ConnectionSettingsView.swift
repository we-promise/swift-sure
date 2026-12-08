import SwiftUI

/// Settings, in the app's own look: a short list of what can be set, each
/// opening its own page. Sure (the server, the subscription, the account),
/// then the app (display, privacy, and the developer tools that only
/// prerelease builds show), then Log Out. Wallet sync is with the accounts it
/// sends, in Accounts.
struct ConnectionSettingsView: View {
  @Environment(\.dismiss) private var dismiss
  var subscriptionAccess: SubscriptionAccessStore
  var connection: SureConnection
  var analytics: (any UsageAnalyticsControlling)? = nil
  var telemetryBuildDetails = TelemetryBuildDetails(postHogProjectToken: nil, sentryDSN: nil)
  var diagnostics: (any DiagnosticsControlling)? = nil
  var wallet: AppleCardConnectionStore? = nil
  @Environment(\.accountManagement) private var accountManagement
  @Environment(\.showsDeveloperSettings) private var showsDeveloperSettings

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: SureTheme.gap) {
          sure
          app
          if connection.canLogOut { logOut }
        }
        .frame(maxWidth: 640, alignment: .leading)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, SureTheme.margin)
        .padding(.bottom, SureTheme.gap)
      }
      .screenBackground()
      .navigationTitle("Settings")
      #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
      }
    }
  }

  // MARK: Sure

  private var sure: some View {
    MoreSection(title: "Sure") {
      NavigationLink {
        SureServerSettingsView(subscriptionAccess: subscriptionAccess, connection: connection)
      } label: {
        DestinationRow(title: "Sure server", detail: "\(serverDetail)", systemImage: "server.rack")
      }
      .accessibilityLabel("Sure server")
      .accessibilityValue(Text(serverDetail))
      NavigationLink {
        SubscriptionAccessView(access: subscriptionAccess)
          .navigationTitle("Subscription")
      } label: {
        DestinationRow(
          title: subscriptionAccess.hasAccess ? "Manage subscription" : "View subscription plans",
          detail: subscriptionAccess.hasAccess
            ? "Your plan and when it renews"
            : "Needed to connect your own Sure server",
          systemImage: "creditcard"
        )
      }
      .accessibilityLabel(subscriptionAccess.hasAccess ? "Manage subscription" : "View subscription plans")
      if connection.isConfigured, let accountManagement {
        NavigationLink {
          SettingsPage(title: "Sure account") {
            AccountSettingsSection(
              store: accountManagement,
              serverName: connection.connectedServerURL?.host ?? connection.serverDisplayName
            )
            .disabled(connection.status == .connecting)
          }
        } label: {
          DestinationRow(title: "Sure account", detail: "Turn on AI, reset your data or delete the account", systemImage: "person.crop.circle")
        }
        .accessibilityLabel("Sure account")
      }
    }
    .padding(.top, 8)
  }

  private var serverDetail: String {
    guard connection.isConfigured, let host = connection.connectedServerURL?.host else {
      return connection.settingsStatusText
    }
    return "\(connection.settingsStatusText) · \(host)"
  }

  // MARK: App

  private var app: some View {
    MoreSection(title: "App") {
      NavigationLink {
        DisplaySettingsView()
      } label: {
        DestinationRow(title: "Display", detail: "Hide amounts and the app icon", systemImage: "eye")
      }
      .accessibilityLabel("Display")
      #if os(iOS)
      if analytics != nil || diagnostics != nil {
        NavigationLink {
          PrivacySettingsView(analytics: analytics, diagnostics: diagnostics)
        } label: {
          DestinationRow(title: "Privacy", detail: "Usage analytics and crash reports", systemImage: "hand.raised")
        }
        .accessibilityLabel("Privacy")
      }
      if showsDeveloperSettings {
        NavigationLink {
          DeveloperSettingsView(wallet: wallet, buildDetails: telemetryBuildDetails)
        } label: {
          DestinationRow(title: "Developer", detail: "Early access, start over and build keys", systemImage: "hammer")
        }
        .accessibilityLabel("Developer")
      }
      #endif
    }
  }

  // MARK: Leaving

  private var logOut: some View {
    Button(role: .destructive) {
      Task { await connection.logOut() }
    } label: {
      Text("Log Out")
        .font(SureTheme.body)
        .foregroundStyle(SureTheme.negative)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .padding(.horizontal, 16)
        .contentShape(.rect)
    }
    .buttonStyle(RowButtonStyle())
    .disabled(connection.status == .connecting || accountManagement?.isBusy == true)
    .rowGroup()
    .padding(.top, 8)
  }
}
