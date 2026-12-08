import Foundation

/// Follows a redirect only when it stays on the origin that was asked.
///
/// Sure's API does not send the app elsewhere. A redirect to another host is
/// a sign-in gateway or a moved address, and following it would send the
/// request, and on some redirects its credentials, to a host the person did
/// not choose. The redirect is handed back instead, for `InterceptedAnswer`.
/// This also keeps a public-demo request on the free host.
///
/// Export downloads, which Sure sends to wherever the file is kept, use their
/// own sessions and do not go through this policy.
final class SureRedirectPolicy: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
  static func allowsRedirect(from original: URL?, to destination: URL?) -> Bool {
    guard let original, let destination,
          let host = original.host?.lowercased(), !host.isEmpty else { return false }
    return original.scheme?.lowercased() == destination.scheme?.lowercased()
      && host == destination.host?.lowercased()
      && original.port == destination.port
  }

  func urlSession(_ session: URLSession, task: URLSessionTask,
                  willPerformHTTPRedirection response: HTTPURLResponse,
                  newRequest request: URLRequest,
                  completionHandler: @escaping (URLRequest?) -> Void) {
    completionHandler(Self.allowsRedirect(from: task.originalRequest?.url, to: request.url) ? request : nil)
  }
}
