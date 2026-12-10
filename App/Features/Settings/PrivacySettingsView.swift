import SwiftUI

/// What leaves the device to help fix and improve the app: usage analytics
/// (PostHog) and crash reports (Sentry), each with its own switch.
struct PrivacySettingsView: View {
  var analytics: (any UsageAnalyticsControlling)?
  var diagnostics: (any DiagnosticsControlling)?

  var body: some View {
    SettingsPage(title: "Privacy") {
      MoreSection(title: "Data sharing") {
        if let analytics {
          SettingsToggleRow(
            title: "Usage analytics",
            detail: analytics.isAvailable
              ? "Which screens you use, sent to PostHog"
              : "Not set up in this build",
            systemImage: "chart.bar.xaxis",
            isOn: Binding(get: { analytics.isEnabled }, set: { analytics.setEnabled($0) })
          )
          .disabled(!analytics.isAvailable)
          .accessibilityHint("Allow Sure to send app usage events to PostHog.")
        }
        if let diagnostics {
          SettingsToggleRow(
            title: "Crash reports",
            detail: diagnostics.isAvailable
              ? "Crash logs and a fixed set of app events, sent to Sentry"
              : "Not set up in this build",
            systemImage: "ladybug",
            isOn: Binding(get: { diagnostics.isEnabled }, set: { diagnostics.setEnabled($0) })
          )
          .disabled(!diagnostics.isAvailable)
          .accessibilityHint("Allow Sure to send crash reports and app diagnostics to Sentry.")
        }
      }
      SettingsNote("Both carry the app version and device model. Neither ever carries amounts, accounts, transactions, your Sure server’s address, credentials or conversations. Neither takes screenshots or recordings. PostHog keeps the network address each event comes from and works out a rough location from it. Either can be turned off at any time.")
    }
  }
}
