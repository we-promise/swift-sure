import SwiftUI

/// The account on the connected Sure server, in Settings: turning AI on,
/// and, in a danger zone, deleting the account, which asks first on the
/// app's own sheet. Sure's household reset is left to its web app.
struct AccountSettingsSection: View {
  var store: AccountManagementStore
  /// The server's host, named in what the person is asked to confirm.
  var serverName: String
  @State private var confirmsDeletion = false

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      MoreSection(title: "AI") {
        Button {
          Task { await store.enableAI() }
        } label: {
          AccountActionRow(title: aiTitle, detail: aiDetail, systemImage: "sparkles")
        }
        .disabled(store.ai == .working || store.ai == .on)
        .accessibilityLabel(aiTitle)
        .accessibilityValue(Text(aiDetail))
      }
      // Apple requires an app that makes accounts to delete them too
      // (App Review Guideline 5.1.1(v)); sign-up is in the app.
      MoreSection(title: "Danger zone") {
        Button {
          confirmsDeletion = true
        } label: {
          AccountActionRow(
            title: "Delete account",
            detail: store.deletion == .working ? "Deleting…" : "Closes your Sure account for good.",
            systemImage: "trash", isDestructive: true
          )
        }
        .disabled(store.isBusy)
        .accessibilityHint("Asks before the account is deleted")
      }
      if case .failed(let message) = store.ai { Notice(message) }
      if case .failed(let message) = store.deletion { Notice(message) }
    }
    .sheet(isPresented: $confirmsDeletion) {
      ConfirmSheet(
        title: "Delete your Sure account?",
        message: "This closes your account on \(serverName) for good and logs you out. You’ll lose access to its data. This cannot be undone. Apple Wallet and your choices for usage analytics and crash reports stay the same.",
        action: "Delete account"
      ) {
        Task { await store.deleteAccount() }
      }
    }
  }

  private var aiTitle: LocalizedStringKey {
    store.ai == .on ? "AI is on" : "Turn on AI"
  }

  private var aiDetail: String {
    switch store.ai {
    case .unknown, .failed: String(localized: "Sure’s AI features for your account.")
    case .working: String(localized: "Asking Sure…")
    case .on: String(localized: "Sure says AI is on for your account.")
    case .off: String(localized: "Sure says AI is still off for your account.")
    }
  }
}

/// A row that does something where it stands, so it has no chevron.
private struct AccountActionRow: View {
  var title: LocalizedStringKey
  var detail: String
  var systemImage: String
  var isDestructive = false
  @Environment(\.isEnabled) private var isEnabled

  var body: some View {
    HStack(spacing: 12) {
      SureSymbol(systemImage)
        .foregroundStyle(SureTheme.muted)
        .frame(width: 40, height: 40)
        .background(SureTheme.raised, in: .circle)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(SureTheme.body)
          .foregroundStyle(isDestructive ? SureTheme.negative : SureTheme.text)
        Text(detail)
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .multilineTextAlignment(.leading)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 8)
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(minHeight: 68)
    .contentShape(.rect)
    .opacity(isEnabled ? 1 : 0.5)
  }
}
