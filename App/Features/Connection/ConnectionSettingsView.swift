import SwiftUI

/// Settings, in the app's own look: a short list of what can be set, each
/// opening its own page. Sure (the server, the subscription, the account),
/// then the app (appearance, privacy, and the developer tools that only
/// prerelease builds show), then Log Out. More pushes it; sign-in's gear
/// shows it in a sheet with Done. Wallet sync is with the accounts it sends,
/// in Accounts.
struct ConnectionSettingsView: View {
  var services: SettingsServices
  @Environment(\.accountManagement) private var accountManagement
  @Environment(\.showsDeveloperSettings) private var showsDeveloperSettings
  @State private var confirmsLogout = false

  private let appBuild = ConnectionTroubleshooting.Build.current()
  private var connection: SureConnection { services.connection }
  private var subscriptionAccess: SubscriptionAccessStore { services.subscriptionAccess }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        sure
        app
        if connection.canLogOut { logOut }
        SettingsNote("Version \(appBuild.version) (\(appBuild.build))")
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle("Settings")
    .navigationBarTitleDisplayMode(.inline)
  }

  // MARK: Sure

  private var sure: some View {
    MoreSection(title: "Sure") {
      NavigationLink {
        SureServerSettingsView(subscriptionAccess: subscriptionAccess, connection: connection)
      } label: {
        DestinationRow(title: "Server", detail: "\(serverDetail)", systemImage: "server.rack")
      }
      .accessibilityLabel("Server")
      .accessibilityValue(Text(serverDetail))
      NavigationLink {
        SubscriptionAccessView(access: subscriptionAccess)
          .navigationTitle("Subscription")
      } label: {
        DestinationRow(
          title: "Subscription",
          detail: subscriptionAccess.hasAccess
            ? "Your plan and when it renews"
            : "Needed to connect your own Sure server",
          systemImage: "creditcard"
        )
      }
      .accessibilityLabel("Subscription")
      if connection.isConfigured, let accountManagement {
        NavigationLink {
          SettingsPage(title: "Account") {
            AccountSettingsSection(
              store: accountManagement,
              serverName: connection.connectedServerURL?.host ?? connection.serverDisplayName
            )
            .disabled(connection.status == .connecting)
          }
        } label: {
          DestinationRow(title: "Account", detail: "Sure’s AI, and deleting the account", systemImage: "person.crop.circle")
        }
        .accessibilityLabel("Account")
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
        AppearanceSettingsView()
      } label: {
        DestinationRow(title: "Appearance", detail: "Hide amounts and the app icon", systemImage: "eye")
      }
      .accessibilityLabel("Appearance")
      if services.analytics != nil || services.diagnostics != nil {
        NavigationLink {
          PrivacySettingsView(analytics: services.analytics, diagnostics: services.diagnostics)
        } label: {
          DestinationRow(title: "Privacy", detail: "Usage analytics and crash reports", systemImage: "hand.raised")
        }
        .accessibilityLabel("Privacy")
      }
      if showsDeveloperSettings {
        NavigationLink {
          DeveloperSettingsView(buildDetails: services.telemetryBuildDetails)
        } label: {
          DestinationRow(title: "Developer", detail: "Early access, connection details and build keys", systemImage: "hammer")
        }
        .accessibilityLabel("Developer")
      }
    }
  }

  // MARK: Leaving

  /// Logging out erases what the app saved for the session and the finished
  /// first run with it, so the app goes back to the start of onboarding.
  private var logOut: some View {
    Button(role: .destructive) {
      confirmsLogout = true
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
    .sheet(isPresented: $confirmsLogout) {
      ConfirmSheet(
        title: "Log out of Sure?",
        message: "This removes saved account data from this device and starts setup again. Your choices for usage analytics and crash reports stay the same.",
        action: "Log Out"
      ) {
        Task { await connection.logOut() }
      }
    }
  }
}
