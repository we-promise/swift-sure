import Foundation
import SureKit

/// Asks an address whether a Sure server answers there and which single
/// sign-on providers it offers, before sign-in is shown for it.
struct ServerProbe: Sendable {
  var dataTransport: any HTTPDataTransport
  var timeout: TimeInterval = 10

  /// Nil when nothing answered. An empty list when the server answered but
  /// offers no providers, or is too old to list them.
  func providers(at address: String) async -> [SSOProvider]? {
    guard let server = try? OAuthServerURL(address.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
    var listing = URLRequest(url: server.appending(path: "api/v1/auth/sso_providers"), timeoutInterval: timeout)
    listing.setValue("application/json", forHTTPHeaderField: "Accept")
    if let (data, response) = try? await dataTransport.data(for: listing),
       let http = response as? HTTPURLResponse {
      if http.statusCode == 200, let list = try? JSONDecoder().decode(Listing.self, from: data) {
        return list.providers.filter { !$0.name.isEmpty }.map {
          SSOProvider(rawValue: $0.name, label: $0.label ?? $0.name, strategy: $0.strategy ?? "")
        }
      }
      if http.statusCode < 500 { return [] }
    }
    // Any HTTP response short of a server error still counts as an answer.
    let home = URLRequest(url: server.url, timeoutInterval: timeout)
    guard let (_, response) = try? await dataTransport.data(for: home),
          let http = response as? HTTPURLResponse, http.statusCode < 500 else { return nil }
    return []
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
