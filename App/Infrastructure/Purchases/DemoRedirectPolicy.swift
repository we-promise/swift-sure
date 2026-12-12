import Foundation
import SureKit

/// Prevent a public-demo request from redirecting outside the free host boundary.
final class DemoRedirectPolicy: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
  static func allowsRedirect(from original: URL?, to destination: URL?) -> Bool {
    guard let host = SureDemoServer.allowedHost(for: original) else { return true }
    return SureDemoServer.allowedHost(for: destination) == host
  }

  func urlSession(_ session: URLSession, task: URLSessionTask,
                  willPerformHTTPRedirection response: HTTPURLResponse,
                  newRequest request: URLRequest,
                  completionHandler: @escaping (URLRequest?) -> Void) {
    completionHandler(Self.allowsRedirect(from: task.originalRequest?.url, to: request.url) ? request : nil)
  }
}
