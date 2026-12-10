import Foundation

/// The analytics and diagnostics keys built into this copy of the app, shown
/// on the Developer page of Debug builds.
struct TelemetryBuildDetails {
  var postHogProjectToken: String?
  var sentryDSN: URL?
}
