import SwiftUI

/// The account on the connected Sure server, in Settings: turning AI on,
/// and, in a danger zone, resetting the household's data and deleting the
/// account. The two that
/// cannot be undone each ask first, on the app's own sheet.
struct AccountSettingsSection: View {
  var store: AccountManagementStore
  /// The server's host, named in what the person is asked to confirm.
  var serverName: String
  @State private var confirmation: Confirmation?

  private enum Confirmation: String, Identifiable {
    case reset, delete
    var id: String { rawValue }
  }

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
          confirmation = .reset
        } label: {
          AccountActionRow(
            title: "Reset account data",
            detail: "Removes everything in your Sure household. Your sign-in stays.",
            systemImage: "arrow.counterclockwise", isDestructive: true
          )
        }
        .disabled(store.isBusy)
        .accessibilityHint("Asks before anything is removed")

        Button {
          confirmation = .delete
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
      status
    }
    .sheet(item: $confirmation) { confirmation in
      switch confirmation {
      case .reset:
        ConfirmSheet(
          title: "Reset your Sure data?",
          message: "This removes every account, transaction, category, tag, merchant, budget and rule for everyone in your household on \(serverName). Your sign-in stays. It cannot be undone.",
          action: "Reset data"
        ) {
          Task { await store.resetData() }
        }
      case .delete:
        ConfirmSheet(
          title: "Delete your Sure account?",
          message: "This closes your account on \(serverName) for good, with the data that goes with it. It cannot be undone. The app then logs out. Apple Wallet on this device is not touched.",
          action: "Delete account"
        ) {
          Task { await store.deleteAccount() }
        }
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

  @ViewBuilder private var status: some View {
    if case .failed(let message) = store.ai { Notice(message) }
    if case .failed(let message) = store.deletion { Notice(message) }
    switch store.reset {
    case .idle:
      EmptyView()
    case .starting:
      line(String(localized: "Asking Sure to reset…"))
    case .running(let remaining):
      VStack(alignment: .leading, spacing: 8) {
        line(Self.runningText(remaining))
        if let progress = store.resetProgress {
          PaceBar(value: progress, limit: 1)
            .frame(height: 6)
            .padding(.horizontal, 4)
            .accessibilityLabel("Reset progress")
            .accessibilityValue(Text(progress, format: .percent.precision(.fractionLength(0))))
        }
        Button("Stop watching", action: store.stopWatchingReset)
          .buttonStyle(PillButtonStyle())
          .accessibilityHint("The reset carries on at Sure")
      }
    case .finished:
      line(String(localized: "Your Sure data has been reset."))
    case .unconfirmed(let remaining):
      VStack(alignment: .leading, spacing: 4) {
        Notice(Self.unconfirmedText(remaining), kind: .warning)
        Button("Check again") {
          Task { await store.checkReset() }
        }
        .buttonStyle(PillButtonStyle())
      }
    case .failed(let message):
      Notice(message)
    }
  }

  private func line(_ text: String) -> some View {
    Text(text)
      .font(SureTheme.small)
      .foregroundStyle(SureTheme.muted)
      .fixedSize(horizontal: false, vertical: true)
      .padding(.horizontal, 4)
  }

  static func runningText(_ remaining: Int?) -> String {
    guard let remaining else { return String(localized: "Sure is removing your data…") }
    return String(localized: "Sure is removing your data. \(left(remaining))")
  }

  static func unconfirmedText(_ remaining: Int?) -> String {
    guard let remaining else {
      return String(localized: "Sure took the reset and may still be working on it.")
    }
    return String(localized: "Sure is still removing your data. \(left(remaining))")
  }

  private static func left(_ remaining: Int) -> String {
    remaining == 1
      ? String(localized: "1 record left.")
      : String(localized: "\(remaining.formatted()) records left.")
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
