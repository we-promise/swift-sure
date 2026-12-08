import SwiftUI

/// How the app draws: amounts hidden or shown, and the home-screen icon.
struct AppearanceSettingsView: View {
  @AppStorage(PrivacyMode.storageKey) private var hidesAmounts = false

  var body: some View {
    SettingsPage(title: "Appearance") {
      MoreSection(title: "Amounts") {
        SettingsToggleRow(
          title: "Hide amounts",
          detail: "Blur every figure, for using the app around others",
          systemImage: "eye.slash",
          isOn: $hidesAmounts
        )
        .accessibilityHint("Blurs every amount in the app")
      }
      SettingsNote("The eye in Home’s top bar does the same.")
      #if os(iOS)
      if AppIconSwitcher.supportsAlternateIcons {
        MoreSection(title: "App icon") {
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
  }
}
