import Foundation
import SureKit

/// Uses a dedicated, anonymous transport, never SureAPITransport. Redirects
/// are stopped by the session and validated before a fresh request is made.
struct MerchantLogoLoader: MerchantLogoLoading {
  let transport: any HTTPDataTransport

  func data(for url: URL) async throws -> Data {
    var destination = url
    for _ in 0..<6 {
      try Task.checkCancellation()
      guard MerchantLogoURL.parse(destination.absoluteString) != nil else {
        throw URLError(.unsupportedURL)
      }
      var request = URLRequest(url: destination, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 15)
      request.setValue("image/*", forHTTPHeaderField: "Accept")
      let (data, response) = try await transport.data(for: request)
      try Task.checkCancellation()
      guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
      if [301, 302, 303, 307, 308].contains(http.statusCode) {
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
}
