import Foundation

/// What asking an address for a Sure server came to. It holds fixed
/// categories and counts only: never the address, a response body or an
/// error's own text.
struct ServerCheckReport: Equatable, Sendable {
  /// Nil when a Sure server answered.
  var failure: ServerCheckFailure?
  /// The status of the last HTTP answer, when one came back.
  var httpStatus: Int?
  var attempts: Int
  var duration: Duration
  /// The shape of the address. It is shown only in the details a person
  /// chooses to share, never sent to analytics or diagnostics.
  var address: ServerAddressShape?
}

/// Why no Sure server answered. A closed vocabulary that is safe to send to
/// diagnostics and analytics.
enum ServerCheckFailure: String, Equatable, Sendable, CaseIterable {
  case invalidAddress = "invalid_address"
  case subscription
  case offline
  case hostNotFound = "host_not_found"
  case cannotConnect = "cannot_connect"
  case timedOut = "timed_out"
  case certificate
  case serverError = "server_error"
  /// A sign-in gateway (a forward-auth proxy) answered in Sure's place.
  case signInGateway = "sign_in_gateway"
  /// The address sends the app on to the same path at another address.
  case movedAddress = "moved_address"
  /// The person left or tried again before an answer came. Not a failure of
  /// the server, so it is neither shown nor reported.
  case cancelled
  case unknown

  /// Worth one more try at once: a new Tailscale or self-hosted name can be
  /// slow the first time while its certificate is issued or a route is found.
  var isWorthRetrying: Bool { self == .timedOut || self == .cannotConnect }
}

/// The kind of address a server check was made against, without the address.
struct ServerAddressShape: Equatable, Sendable {
  enum Host: String, Equatable, Sendable {
    case tailscale, ipAddress = "ip_address", local, domain
  }
  var host: Host
  var hasPort: Bool
  var hasPath: Bool

  init(host: Host, hasPort: Bool, hasPath: Bool) {
    self.host = host
    self.hasPort = hasPort
    self.hasPath = hasPath
  }

  init(_ url: URL) {
    let name = (url.host ?? "").lowercased()
    host = if name.hasSuffix(".ts.net") {
      .tailscale
    } else if name.contains(":") || name.split(separator: ".").allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) {
      .ipAddress
    } else if name == "localhost" || name.hasSuffix(".local") || name.hasSuffix(".lan") || name.hasSuffix(".home.arpa") || !name.contains(".") {
      .local
    } else {
      .domain
    }
    hasPort = url.port != nil
    hasPath = !url.path.isEmpty && url.path != "/"
  }
}
