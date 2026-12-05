import SwiftUI

struct ConnectionPresentationModifier: ViewModifier {
  @Binding var presentation: ConnectionPresentation?
  var subscriptionAccess: SubscriptionAccessStore
  var connection: SureConnection
  var analytics: (any UsageAnalyticsControlling)? = nil
  var telemetryBuildDetails = TelemetryBuildDetails(postHogProjectToken: nil, sentryDSN: nil)
  var diagnostics: (any DiagnosticsControlling)? = nil
  var financeKitSync: FinanceKitSyncStore? = nil
  var wallet: AppleCardConnectionStore? = nil
  @Environment(\.startOver) private var startOver

  func body(content: Content) -> some View {
    content
      .environment(\.showSignIn) { presentation = .signIn }
      .environment(\.showConnectionSettings) { presentation = .settings }
      .sheet(item: $presentation) { destination in
        switch destination {
        case .settings:
          ConnectionSettingsView(
            subscriptionAccess: subscriptionAccess, connection: connection, analytics: analytics,
            telemetryBuildDetails: telemetryBuildDetails, diagnostics: diagnostics,
            financeKitSync: financeKitSync, wallet: wallet
          )
          .environment(\.startOver, closingSettings(startOver))
        case .signIn:
          SignInView(subscriptionAccess: subscriptionAccess, connection: connection,
            showConnectionSettings: { presentation = .settings })
        }
      }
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
