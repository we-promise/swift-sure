import SwiftUI

/// The Sure server, pushed from Settings: a card that says whether the app
/// is connected and how, the address, and the API key in a section of its
/// own, closed until asked for.
struct SureServerSettingsView: View {
  var subscriptionAccess: SubscriptionAccessStore
  @Bindable var connection: SureConnection
  @State private var showsAPIKey = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    SettingsPage(title: "Server") {
      statusCard
        .padding(.top, 8)
      VStack(alignment: .leading, spacing: 8) {
        heading("Address")
        serverField
          .rowGroup()
      }
      VStack(alignment: .leading, spacing: 8) {
        heading("API key")
        VStack(alignment: .leading, spacing: 0) {
          apiKeyRow
          if showsAPIKey {
            apiKeyControls
              .padding(.horizontal, 16)
              .padding(.bottom, 16)
          }
        }
        .rowGroup()
      }
    }
  }

  private var allowsCredentialEntry: Bool { subscriptionAccess.hasAccess || connection.isDemoServer }

  // MARK: Status

  private var statusCard: some View {
    HStack(spacing: 14) {
      Image(systemName: statusSymbol)
        .font(.system(size: 22, weight: .semibold))
        .foregroundStyle(statusColor)
        .frame(width: 52, height: 52)
        .background(statusColor.opacity(0.14), in: .circle)
        .symbolEffect(.pulse, isActive: connection.status == .connecting && !reduceMotion)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 3) {
        Text(connection.settingsStatusText)
          .font(SureTheme.bodyStrong)
          .foregroundStyle(SureTheme.text)
          .fixedSize(horizontal: false, vertical: true)
        if let detail = statusDetail {
          Text(detail)
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      Spacer(minLength: 0)
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .rowGroup()
    .accessibilityElement(children: .combine)
  }

  private var statusSymbol: String {
    switch connection.status {
    case .connected: "checkmark.shield.fill"
    case .connecting: "arrow.triangle.2.circlepath"
    case .requiresSecondFactor: "lock.fill"
    case .failed: "exclamationmark.triangle.fill"
    case .notConnected: "bolt.horizontal.circle"
    }
  }

  private var statusColor: Color {
    switch connection.status {
    case .connected: SureTheme.positive
    case .failed: SureTheme.negative
    default: SureTheme.muted
    }
  }

  /// The host and how the app signed in, once there is a connection.
  private var statusDetail: String? {
    guard connection.status == .connected else {
      return connection.isConfigured ? nil : String(localized: "Add your server’s address to sign in.")
    }
    let host = connection.connectedServerURL?.host ?? connection.serverDisplayName
    let method = connection.isOAuthConnected
      ? String(localized: "signed in with your Sure login")
      : String(localized: "signed in with an API key")
    return "\(host) · \(method)"
  }

  private func heading(_ title: LocalizedStringKey) -> some View {
    Text(title)
      .font(SureTheme.section)
      .foregroundStyle(SureTheme.text)
      .padding(.horizontal, 4)
      .accessibilityAddTraits(.isHeader)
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
