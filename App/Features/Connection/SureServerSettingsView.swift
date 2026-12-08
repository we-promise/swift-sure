import SwiftUI

/// The Sure server, pushed from Settings: whether the app is connected, the
/// address, and the API key, closed until asked for.
struct SureServerSettingsView: View {
  var subscriptionAccess: SubscriptionAccessStore
  @Bindable var connection: SureConnection
  @State private var showsAPIKey = false

  var body: some View {
    SettingsPage(title: "Sure server") {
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
      .padding(.top, 8)
    }
  }

  private var allowsCredentialEntry: Bool { subscriptionAccess.hasAccess || connection.isDemoServer }

  private var status: some View {
    HStack(spacing: 10) {
      Circle()
        .fill(statusColor)
        .frame(width: 8, height: 8)
        .accessibilityHidden(true)
      Text(connection.settingsStatusText)
        .font(SureTheme.body)
        .foregroundStyle(SureTheme.text)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 16)
    .frame(minHeight: 56)
    .accessibilityElement(children: .combine)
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
}

extension SureConnection {
  /// One line on the connection, for Settings and its server page.
  var settingsStatusText: String {
    switch status {
    case .connected:
      isOAuthConnected ? String(localized: "Connected securely") : String(localized: "Connected to Sure")
    case .failed(let message): message
    default: status.label
    }
  }
}
