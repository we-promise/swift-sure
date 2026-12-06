import Foundation

/// A single sign-on provider a Sure server offers. Servers name their own
/// (Authentik, Keycloak, Okta and so on), so this is whatever the server
/// lists, not a fixed set.
struct SSOProvider: Hashable, Sendable {
  /// The name the server's `/auth/mobile/<name>` route expects.
  var rawValue: String
  /// The button text the server gives for it.
  var label: String
  var strategy = ""

  static let google = SSOProvider(rawValue: "google_oauth2", label: "Continue with Google", strategy: "google_oauth2")
  static let apple = SSOProvider(rawValue: "apple", label: "Continue with Apple", strategy: "apple")

  var isApple: Bool { strategy == "apple" || rawValue == "apple" }
  var isGoogle: Bool { strategy == "google_oauth2" || rawValue == "google_oauth2" }

  var displayName: String {
    if isGoogle { return "Google" }
    if isApple { return "Apple" }
    return label
  }
}
