import Foundation

/// Asks an address whether a web server answers there, before sign-in is
/// offered for it. Any HTTP response short of a server error counts.
struct ServerProbe: Sendable {
  var dataTransport: any HTTPDataTransport
  var timeout: TimeInterval = 10

  func answers(_ address: String) async -> Bool {
    guard let server = try? OAuthServerURL(address.trimmingCharacters(in: .whitespacesAndNewlines)) else { return false }
    var request = URLRequest(url: server.url, timeoutInterval: timeout)
    request.httpMethod = "GET"
    guard let (_, response) = try? await dataTransport.data(for: request),
          let http = response as? HTTPURLResponse else { return false }
    return http.statusCode < 500
  }
}
