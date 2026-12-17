import Foundation
import SureKit

/// Hands a redirect back instead of following it: the body of a 3xx answer
/// becomes a `RedirectLocationDTO` holding the address it points to. The session underneath must not follow
/// redirects itself (`RedirectHaltingDelegate`).
///
/// A download that Sure answers with a redirect is fetched in two steps, so
/// the credentials sent to Sure are never forwarded to wherever the file is
/// kept.
struct RedirectLocationHTTPDataTransport: HTTPDataTransport {
  var base: any HTTPDataTransport

  func data(for request: URLRequest) async throws -> (Data, URLResponse) {
    let (data, response) = try await base.data(for: request)
    guard let http = response as? HTTPURLResponse, (300..<400).contains(http.statusCode) else {
      return (data, response)
    }
    let destination = Self.destination(of: http, for: request.url)
    let body = try JSONEncoder().encode(RedirectLocationDTO(location: destination?.absoluteString))
    return (body, response)
  }

  /// Where a redirect leads, or nil when it may not be followed. The address
  /// must be HTTPS, unless it stays on the very origin that was asked (which
  /// covers a local development server).
  static func destination(of response: HTTPURLResponse, for requestURL: URL?) -> URL? {
    guard let location = response.value(forHTTPHeaderField: "Location"), !location.isEmpty,
          let requestURL,
          let url = URL(string: location, relativeTo: requestURL)?.absoluteURL,
          let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
          let scheme = components.scheme?.lowercased(),
          let host = components.host, !host.isEmpty,
          components.user == nil, components.password == nil,
          DemoRedirectPolicy.allowsRedirect(from: requestURL, to: url) else {
      return nil
    }
    if scheme == "https" { return url }
    let sameOrigin = scheme == requestURL.scheme?.lowercased()
      && host.lowercased() == requestURL.host?.lowercased()
      && components.port == requestURL.port
    return sameOrigin ? url : nil
  }
}

/// Where a redirect leads. Nil when the address may not be followed.
struct RedirectLocationDTO: Codable, Equatable {
  var location: String?
}

/// Stops a session from following redirects, so the answer is the redirect itself.
final class RedirectHaltingDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
  func urlSession(_ session: URLSession, task: URLSessionTask,
                  willPerformHTTPRedirection response: HTTPURLResponse,
                  newRequest request: URLRequest,
                  completionHandler: @escaping (URLRequest?) -> Void) {
    completionHandler(nil)
  }
}
