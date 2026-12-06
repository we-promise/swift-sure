import SwiftUI

/// Settings, in the app's own look: the Sure server and how the app signs in
/// to it, the subscription, and privacy. Wallet sync is with the accounts it
/// sends, in Accounts.
struct ConnectionSettingsView: View {
  @Environment(\.dismiss) private var dismiss
  var subscriptionAccess: SubscriptionAccessStore
  @Bindable var connection: SureConnection
  var analytics: (any UsageAnalyticsControlling)? = nil
  var telemetryBuildDetails = TelemetryBuildDetails(postHogProjectToken: nil, sentryDSN: nil)
  var diagnostics: (any DiagnosticsControlling)? = nil
  var wallet: AppleCardConnectionStore? = nil
  @Environment(\.accountManagement) private var accountManagement
  @State private var showsAPIKey = false
  @AppStorage(PrivacyMode.storageKey) private var hidesAmounts = false

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: SureTheme.gap) {
          server
          MoreSection(title: "Subscription") {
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
          }
          appearance
          privacy
          if connection.isConfigured, let accountManagement {
            AccountSettingsSection(
              store: accountManagement,
              serverName: connection.connectedServerURL?.host ?? connection.serverDisplayName
            )
            .disabled(connection.status == .connecting)
          }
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

  private var allowsCredentialEntry: Bool { subscriptionAccess.hasAccess || connection.isDemoServer }

  // MARK: Sure server

  private var server: some View {
    VStack(alignment: .leading, spacing: 8) {
      heading("Sure server")
      VStack(alignment: .leading, spacing: 0) {
        status
        RowRule(inset: .text)
        serverField
        RowRule(inset: .text)
        apiKeyRow
        if showsAPIKey {
          apiKeyControls
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
      }
      .rowGroup()
    }
    .padding(.top, 8)
  }

  private var status: some View {
    HStack(spacing: 10) {
      Circle()
        .fill(statusColor)
        .frame(width: 8, height: 8)
        .accessibilityHidden(true)
      Text(statusText)
        .font(SureTheme.body)
        .foregroundStyle(SureTheme.text)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 16)
    .frame(minHeight: 56)
    .accessibilityElement(children: .combine)
  }

  private var statusText: String {
    switch connection.status {
    case .connected:
      connection.isOAuthConnected ? String(localized: "Connected securely") : String(localized: "Connected to Sure")
    case .failed(let message): message
    default: connection.status.label
    }
  }

  private var statusColor: Color {
    switch connection.status {
    case .connected: SureTheme.positive
    case .failed: SureTheme.negative
    default: SureTheme.track
    }
  }

  private var serverField: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("Server URL")
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
      TextField("Server URL", text: $connection.serverURL, prompt: Text(verbatim: "https://sure.example.com"))
        .textFieldStyle(.plain)
        .font(SureTheme.body)
        .foregroundStyle(SureTheme.text)
        .accessibilityLabel("Server URL")
        .accessibilityIdentifier("settings-server-url")
        #if os(iOS)
        .keyboardType(.URL)
        .textContentType(.URL)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        #endif
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
  }

  /// The other way to sign in, for a server with no password or single
  /// sign-on to use. Closed until asked for.
  private var apiKeyRow: some View {
    Button {
      withAnimation(.snappy(duration: 0.25)) { showsAPIKey.toggle() }
    } label: {
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 2) {
          Text("API key access")
            .font(SureTheme.body)
            .foregroundStyle(SureTheme.text)
          Text("Another way to sign in, for servers without a password or single sign-on.")
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        Spacer(minLength: 8)
        Image(systemName: "chevron.down")
          .font(SureTheme.glyphSmall)
          .foregroundStyle(SureTheme.muted)
          .rotationEffect(.degrees(showsAPIKey ? 180 : 0))
          .accessibilityHidden(true)
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
      .frame(minHeight: 56)
      .contentShape(.rect)
    }
    .buttonStyle(RowButtonStyle())
    .accessibilityLabel("API key access")
    .accessibilityValue(showsAPIKey ? Text("Open") : Text("Closed"))
  }

  @ViewBuilder
  private var apiKeyControls: some View {
    if allowsCredentialEntry {
      VStack(alignment: .leading, spacing: 10) {
        Text("Create a read/write API key in Sure under Settings → API Key.")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .fixedSize(horizontal: false, vertical: true)
        SecureField("Paste your Sure API key", text: $connection.apiKey)
          .textFieldStyle(.plain)
          .font(SureTheme.body)
          .accessibilityLabel("API key")
          .accessibilityIdentifier("settings-api-key")
          #if os(iOS)
          .textContentType(.password)
          #endif
          .padding(.horizontal, 14)
          .frame(minHeight: 48)
          .background(SureTheme.raised, in: .rect(cornerRadius: 12))
        if connection.isAPIKeyStored {
          Label("Saved in Keychain", systemImage: "key.fill")
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
        }
        Button(connection.isAPIKeyStored ? "Reconnect" : "Save and connect") {
          Task { await connection.connectWithAPIKey() }
        }
        .buttonStyle(PillButtonStyle())
        .disabled(!connection.canConnectWithAPIKey || connection.status == .connecting)
      }
    } else {
      Text("Start or restore a subscription before connecting with an API key. The public demo remains free.")
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  // MARK: Appearance

  @ViewBuilder
  private var appearance: some View {
    #if os(iOS)
    if AppIconSwitcher.supportsAlternateIcons {
      MoreSection(title: "Appearance") {
        NavigationLink {
          AppIconSettingsView()
        } label: {
          DestinationRow(title: "App icon", detail: "Sure's wordmark in other colours", systemImage: "app.badge")
        }
        .accessibilityLabel("App icon")
      }
    }
    #endif
  }

  // MARK: Privacy

  private var privacy: some View {
    MoreSection(title: "Privacy") {
      Toggle(isOn: $hidesAmounts) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Hide amounts")
            .font(SureTheme.body)
            .foregroundStyle(SureTheme.text)
          Text("Blur every figure, for using the app around others")
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
        }
      }
      .tint(SureTheme.text)
      .padding(.horizontal, 16)
      .frame(minHeight: 56)
      .accessibilityHint("Blurs every amount in the app")
      #if os(iOS)
      if let analytics {
        NavigationLink {
          AnalyticsSettingsView(analytics: analytics, buildDetails: telemetryBuildDetails)
        } label: {
          DestinationRow(title: "Usage analytics", detail: "What the app reports about its use", systemImage: "chart.bar.xaxis")
        }
        .accessibilityLabel("Usage analytics")
      }
      if let diagnostics {
        NavigationLink {
          DiagnosticsSettingsView(diagnostics: diagnostics, wallet: wallet)
        } label: {
          DestinationRow(title: "Diagnostics", detail: "Logs for when something goes wrong", systemImage: "ladybug")
        }
        .accessibilityLabel("Diagnostics")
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

  private func heading(_ title: LocalizedStringKey) -> some View {
    Text(title)
      .font(SureTheme.section)
      .foregroundStyle(SureTheme.text)
      .padding(.horizontal, 4)
      .accessibilityAddTraits(.isHeader)
  }
}
