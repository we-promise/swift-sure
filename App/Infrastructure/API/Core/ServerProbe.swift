import Foundation
import SureKit

/// What a server check found: the sign-on providers when a Sure server
/// answered, and the report either way.
struct ServerCheck: Equatable, Sendable {
  /// Nil when nothing answered.
  var providers: [SSOProvider]?
  var report: ServerCheckReport
}

/// Asks an address whether a Sure server answers there and which single
/// sign-on providers it offers, before sign-in is shown for it.
struct ServerProbe: Sendable {
  var dataTransport: any HTTPDataTransport
  /// Generous: the first HTTPS request to a new Tailscale name waits while
  /// Tailscale has its certificate issued, which has taken over 30 seconds.
  var timeout: TimeInterval = 30
  /// One more try for a timeout or a refused connection, which a new name
  /// often gets only the first time.
  var attempts = 2
  var now: @Sendable () -> ContinuousClock.Instant = { .now }

  /// Nil when nothing answered. An empty list when the server answered but
  /// offers no providers, or is too old to list them.
  func providers(at address: String) async -> [SSOProvider]? {
    await check(address).providers
  }

  func check(_ address: String) async -> ServerCheck {
    let started = now()
    guard let server = try? OAuthServerURL(address.trimmingCharacters(in: .whitespacesAndNewlines)) else {
      return ServerCheck(providers: nil, report: ServerCheckReport(
        failure: .invalidAddress, attempts: 0, duration: .zero))
    }
    var answer = Answer.failed(.unknown, status: nil)
    var made = 0
    for _ in 0..<max(1, attempts) {
      made += 1
      answer = await ask(server)
      guard case .failed(let failure, _) = answer, failure.isWorthRetrying, !Task.isCancelled else { break }
    }
    var report = ServerCheckReport(attempts: made, duration: started.duration(to: now()),
      address: ServerAddressShape(server.url))
    switch answer {
    case .found(let providers, let status):
      report.httpStatus = status
      return ServerCheck(providers: providers, report: report)
    case .failed(let failure, let status):
      report.failure = failure
      report.httpStatus = status
      return ServerCheck(providers: nil, report: report)
    }
  }

  private enum Answer {
    case found([SSOProvider], status: Int)
    case failed(ServerCheckFailure, status: Int?)
  }

  private func ask(_ server: OAuthServerURL) async -> Answer {
    var listing = URLRequest(url: server.appending(path: "api/v1/auth/sso_providers"), timeoutInterval: timeout)
    listing.setValue("application/json", forHTTPHeaderField: "Accept")
    do {
      let (data, response) = try await dataTransport.data(for: listing)
      if let http = response as? HTTPURLResponse {
        // Before anything under 500 is taken for Sure: a gateway's login
        // page would otherwise pass as a server with no providers.
        if let intercepted = InterceptedAnswer(http, requestURL: listing.url) {
          return .failed(ServerCheckFailure(intercepted), status: http.statusCode)
        }
        if http.statusCode == 200, let list = try? JSONDecoder().decode(Listing.self, from: data) {
          return .found(list.providers.filter { !$0.name.isEmpty }.map {
            SSOProvider(rawValue: $0.name, label: $0.label ?? $0.name, strategy: $0.strategy ?? "")
          }, status: http.statusCode)
        }
        if http.statusCode < 500 { return .found([], status: http.statusCode) }
      }
    } catch {
      // Nothing reached the server; asking its home page would only wait again.
      return .failed(Self.failure(error), status: nil)
    }
    // A server error on the listing: any answer short of one on the home page
    // still counts as a Sure server.
    do {
      let home = URLRequest(url: server.url, timeoutInterval: timeout)
      let (_, response) = try await dataTransport.data(for: home)
      guard let http = response as? HTTPURLResponse else { return .failed(.unknown, status: nil) }
      // The home page is HTML by nature, so only a redirect away counts here.
      if (300..<400).contains(http.statusCode), let intercepted = InterceptedAnswer(http, requestURL: home.url) {
        return .failed(ServerCheckFailure(intercepted), status: http.statusCode)
      }
      return http.statusCode < 500 ? .found([], status: http.statusCode) : .failed(.serverError, status: http.statusCode)
    } catch {
      return .failed(Self.failure(error), status: nil)
    }
  }

  static func failure(_ error: Error) -> ServerCheckFailure {
    if error is CancellationError { return .cancelled }
    if error is BackendAccessError { return .subscription }
    guard let error = error as? URLError else { return .unknown }
    switch error.code {
    case .cancelled: return .cancelled
    case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff, .callIsActive: return .offline
    case .cannotFindHost, .dnsLookupFailed: return .hostNotFound
    case .cannotConnectToHost, .networkConnectionLost: return .cannotConnect
    case .timedOut: return .timedOut
    case .secureConnectionFailed, .serverCertificateHasBadDate, .serverCertificateUntrusted,
      .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid, .clientCertificateRejected,
      .clientCertificateRequired, .appTransportSecurityRequiresSecureConnection: return .certificate
    default: return .unknown
    }
  }

  private struct Listing: Decodable {
    struct Provider: Decodable {
      var name: String
      var strategy: String?
      var label: String?
    }
    var providers: [Provider]
  }
}

extension ServerCheckFailure {
  init(_ answer: InterceptedAnswer) {
    self = switch answer {
    case .signInGateway: .signInGateway
    case .movedAddress: .movedAddress
    }
  }
}
