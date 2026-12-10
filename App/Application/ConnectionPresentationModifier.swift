import SwiftUI

struct ConnectionPresentationModifier: ViewModifier {
  @Binding var presentation: ConnectionPresentation?
  var subscriptionAccess: SubscriptionAccessStore
  var connection: SureConnection
  var analytics: (any UsageAnalyticsControlling)? = nil
  var telemetryBuildDetails = TelemetryBuildDetails(postHogProjectToken: nil, sentryDSN: nil)
  var diagnostics: (any DiagnosticsControlling)? = nil
  var wallet: AppleCardConnectionStore? = nil
  /// Where setup is full screen, signing in starts it instead of the sheet.
  var startSetup: (() -> Void)? = nil
  @State private var setupIsWaiting = false

  func body(content: Content) -> some View {
    content
      .environment(\.showSignIn, showSignIn)
      .environment(\.showConnectionSettings) { presentation = .settings }
      .environment(\.settingsServices, settings)
      .sheet(item: $presentation, onDismiss: startWaitingSetup) { destination in
        switch destination {
        case .settings:
          // Only sign-in's gear gets here; More pushes Settings instead.
          NavigationStack {
            ConnectionSettingsView(services: settings)
              .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                  Button("Done") { presentation = nil }
                }
              }
          }
          .environment(\.showSignIn, showSignIn)
        case .signIn:
          SignInView(subscriptionAccess: subscriptionAccess, connection: connection,
            showConnectionSettings: { presentation = .settings })
        }
      }
  }

  private func showSignIn() {
    guard let startSetup else {
      presentation = .signIn
      return
    }
    // A cover cannot go up while a sheet is still coming down.
    if presentation == nil {
      startSetup()
    } else {
      setupIsWaiting = true
      presentation = nil
    }
  }

  private func startWaitingSetup() {
    guard setupIsWaiting else { return }
    setupIsWaiting = false
    startSetup?()
  }

  private var settings: SettingsServices {
    SettingsServices(
      subscriptionAccess: subscriptionAccess, connection: connection, analytics: analytics,
      telemetryBuildDetails: telemetryBuildDetails, diagnostics: diagnostics, wallet: wallet
    )
  }
}
