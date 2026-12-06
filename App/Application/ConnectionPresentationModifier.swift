import SwiftUI

struct ConnectionPresentationModifier: ViewModifier {
  @Binding var presentation: ConnectionPresentation?
  var subscriptionAccess: SubscriptionAccessStore
  var connection: SureConnection
  var analytics: (any UsageAnalyticsControlling)? = nil
  var telemetryBuildDetails = TelemetryBuildDetails(postHogProjectToken: nil, sentryDSN: nil)
  var diagnostics: (any DiagnosticsControlling)? = nil
  var wallet: AppleCardConnectionStore? = nil
  var bankConnections: BankConnectionsStore? = nil
  /// Where setup is full screen, signing in starts it instead of the sheet.
  var startSetup: (() -> Void)? = nil
  @State private var setupIsWaiting = false
  @Environment(\.startOver) private var startOver

  func body(content: Content) -> some View {
    content
      .environment(\.showSignIn, showSignIn)
      .environment(\.showConnectionSettings) { presentation = .settings }
      .sheet(item: $presentation, onDismiss: startWaitingSetup) { destination in
        switch destination {
        case .settings:
          ConnectionSettingsView(
            subscriptionAccess: subscriptionAccess, connection: connection, analytics: analytics,
            telemetryBuildDetails: telemetryBuildDetails, diagnostics: diagnostics,
            wallet: wallet, bankConnections: bankConnections
          )
          .environment(\.startOver, closingSettings(startOver))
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

  /// First run is a full-screen cover, so settings has to be out of the way
  /// before starting over brings it back.
  private func closingSettings(_ action: (@MainActor () async -> Void)?) -> (@MainActor () async -> Void)? {
    guard let action else { return nil }
    return {
      presentation = nil
      await action()
    }
  }
}
