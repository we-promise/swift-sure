import Foundation

/// An answer that came from something in front of Sure instead of Sure.
///
/// Sure's API answers in JSON and never sends the app to a login page. A
/// forward-auth proxy (Authelia, Authentik, oauth2-proxy, Cloudflare Access)
/// does: it redirects a request it has no session cookie for, or answers with
/// its own login page. The app's requests never carry that browser cookie, so
/// such an answer cannot be got past by signing in to Sure again.
public enum InterceptedAnswer: Equatable, Sendable {
  /// A sign-in gateway answered: a redirect to its login, or the login page.
  case signInGateway
  /// The server sent the request to the same path at another address, as
  /// from a bare domain to its `www` name.
  case movedAddress

  /// Classifies the answer to a request for JSON, or nil when it may be
  /// Sure's own. The session underneath must not follow a redirect to
  /// another host, so that the redirect itself arrives here.
  ///
  /// `isExpectedStatus` is true when the operation documents the status. A
  /// documented redirect (Sure's answer to an export download) is then Sure's
  /// own.
  public init?(_ response: HTTPURLResponse, requestURL: URL?, isExpectedStatus: Bool = false) {
    let status = response.statusCode
    if (300..<400).contains(status), status != 304 {
      guard !isExpectedStatus else { return nil }
      self = Self.isMove(response, from: requestURL) ? .movedAddress : .signInGateway
      return
    }
    if status == 407 {
      self = .signInGateway
      return
    }
    // Only where a login page would stand in for Sure's JSON. A proxy's own
    // error pages (502, 504) and a missing route (404) are HTML too, and say
    // nothing about a gateway.
    guard (200..<300).contains(status) || status == 401 || status == 403,
          Self.isHTML(response) else { return nil }
    self = .signInGateway
  }

  private static func isHTML(_ response: HTTPURLResponse) -> Bool {
    guard let type = response.value(forHTTPHeaderField: "Content-Type")?.lowercased() else { return false }
    return type.hasPrefix("text/html") || type.hasPrefix("application/xhtml+xml")
  }

  /// The same path and query on another host: a canonical-name redirect, not
  /// a login. A gateway's login has its own path (`/?rd=…`, `/oauth2/start`).
  private static func isMove(_ response: HTTPURLResponse, from requestURL: URL?) -> Bool {
    guard let requestURL,
          let location = response.value(forHTTPHeaderField: "Location"),
          let destination = URL(string: location, relativeTo: requestURL)?.absoluteURL,
          let host = destination.host?.lowercased(), !host.isEmpty,
          host != requestURL.host?.lowercased() else { return false }
    return destination.path == requestURL.path && destination.query == requestURL.query
  }
}
