import Foundation
import SureKit

/// Uses the gated image transport and the committed API session. Credentials
/// are allowed only on the exact uploaded-logo API route; redirects from that
/// route are never followed. Third-party redirects remain anonymous.
struct MerchantLogoLoader: MerchantLogoLoading {
  let transport: any HTTPDataTransport
  var session: (any SureRequestContextProviding)? = nil

  func data(for url: URL) async throws -> Data {
    let context = try? await session?.requestContext()
    let authenticated = context.map { Self.isUploadedLogo(url, server: $0.baseURL) } ?? false
    var destination = url
    for _ in 0..<6 {
      try Task.checkCancellation()
      guard MerchantLogoURL.parse(destination.absoluteString) != nil else {
        throw URLError(.unsupportedURL)
      }
      var request = URLRequest(url: destination, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 15)
      request.setValue("image/*", forHTTPHeaderField: "Accept")
      if authenticated, let context {
        SureConnectionRequestAuthorizer(authorization: context.authorization).authorize(&request)
      }
      let (data, response) = try await transport.data(for: request)
      try Task.checkCancellation()
      if authenticated {
        guard let context, (try? await session?.requestContext()) == context else {
          throw CancellationError()
        }
      }
      guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
      if [301, 302, 303, 307, 308].contains(http.statusCode) {
        guard !authenticated else { throw URLError(.redirectToNonExistentLocation) }
        guard let location = http.value(forHTTPHeaderField: "Location"),
              let next = URL(string: location, relativeTo: destination)?.absoluteURL,
              MerchantLogoURL.parse(next.absoluteString) != nil else { throw URLError(.unsupportedURL) }
        destination = next
        continue
      }
      guard (200..<300).contains(http.statusCode),
            http.mimeType?.lowercased().hasPrefix("image/") == true,
            !data.isEmpty, data.count <= 5 * 1_024 * 1_024 else { throw URLError(.badServerResponse) }
      return data
    }
    throw URLError(.httpTooManyRedirects)
  }

  static func isUploadedLogo(_ url: URL, server: URL) -> Bool {
    guard MerchantLogoURL.parse(url.absoluteString) != nil,
          url.scheme?.lowercased() == server.scheme?.lowercased(),
          url.host?.lowercased() == server.host?.lowercased(),
          (url.port ?? 443) == (server.port ?? 443),
          let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
          let base = URLComponents(url: server, resolvingAgainstBaseURL: false) else { return false }
    let prefix = base.percentEncodedPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    let segments = parts.percentEncodedPath.split(separator: "/", omittingEmptySubsequences: false)
    let baseSegments = prefix.isEmpty ? [String]() : prefix.components(separatedBy: "/")
    let expectedPrefix = [""] + baseSegments + ["api", "v1", "merchants"]
    guard segments.count == expectedPrefix.count + 2,
          Array(segments.prefix(expectedPrefix.count)).map(String.init) == expectedPrefix,
          UUID(uuidString: String(segments[expectedPrefix.count])) != nil,
          segments.last == "logo" else { return false }
    return true
  }
}
