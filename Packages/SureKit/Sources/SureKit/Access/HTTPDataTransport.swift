import Foundation

public protocol HTTPDataTransport: Sendable {
  func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

public struct URLSessionHTTPDataTransport: HTTPDataTransport, @unchecked Sendable {
  public var session: URLSession

  public init(session: URLSession) {
    self.session = session
  }

  public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
    try await session.data(for: request)
  }
}
