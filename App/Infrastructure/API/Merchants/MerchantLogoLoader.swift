import Foundation
import SureKit

/// Only the committed Sure origin's uploaded-logo route may receive a request.
/// The injected session transport halts redirects; no anonymous artwork is fetched.
struct MerchantLogoLoader: MerchantLogoLoading {
  let transport: any HTTPDataTransport
  let session: any SureRequestContextProviding

  func data(for url: URL) async throws -> Data {
    try Task.checkCancellation()
    let context = try await session.requestContext()
    guard Self.isUploadedLogo(url, server: context.baseURL) else {
      throw URLError(.unsupportedURL)
    }
    var request = URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 15)
    request.setValue("image/*", forHTTPHeaderField: "Accept")
    SureConnectionRequestAuthorizer(authorization: context.authorization).authorize(&request)
    let (data, response) = try await transport.data(for: request)
    try Task.checkCancellation()
    guard (try? await session.requestContext()) == context else { throw CancellationError() }
    guard let http = response as? HTTPURLResponse,
          (200..<300).contains(http.statusCode),
          http.mimeType?.lowercased().hasPrefix("image/") == true,
          !data.isEmpty, data.count <= 5 * 1_024 * 1_024 else { throw URLError(.badServerResponse) }
    return data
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
