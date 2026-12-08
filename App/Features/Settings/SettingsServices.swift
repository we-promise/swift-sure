import Foundation

/// What Settings needs from the app, handed down from the composition root so
/// More can push Settings without carrying each piece itself.
struct SettingsServices {
  var subscriptionAccess: SubscriptionAccessStore
  var connection: SureConnection
  var analytics: (any UsageAnalyticsControlling)? = nil
  var telemetryBuildDetails = TelemetryBuildDetails(postHogProjectToken: nil, sentryDSN: nil)
  var diagnostics: (any DiagnosticsControlling)? = nil
  /// Nil where Wallet is not part of the build.
  var wallet: AppleCardConnectionStore? = nil
}
