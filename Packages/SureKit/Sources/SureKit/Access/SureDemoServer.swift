import Foundation

/// The public demo is available without a StoreKit entitlement.
public enum SureDemoServer {
  public static let baseURL = URL(string: "https://app.sure.am")!
  public static let email = "user@example.com"
  public static let password = "Password1!"

  public static func matchesBaseURL(_ url: URL?) -> Bool {
    guard allowsRequest(to: url), let url else { return false }
    return url.path.isEmpty || url.path == "/"
  }

  public static func allowsRequest(to url: URL?) -> Bool {
    allowedHost(for: url) != nil
  }

  /// Keep existing demo connections working without allowing credentials or
  /// tokens to follow redirects between the two hostnames.
  public static func allowedHost(for url: URL?) -> String? {
    guard let url,
          let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
          components.scheme?.lowercased() == "https",
          let host = components.host?.lowercased(),
          host == baseURL.host || host == "demo.sure.am",
          components.port == nil || components.port == 443,
          components.user == nil, components.password == nil else { return nil }
    return host
  }
}
