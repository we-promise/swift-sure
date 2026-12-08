import Foundation
import Observation
import SureKit

/// A bounded, memory-only image cache, separate from authenticated responses.
/// Replaced on a committed connection change so no image survives logout.
@MainActor
@Observable
final class MerchantLogoAssembly {
  private let gate: BackendAccessGate
  private var session: URLSession
  private(set) var generation = 0
  private(set) var loader: MerchantLogoLoader

  init(gate: BackendAccessGate) {
    self.gate = gate
    let session = Self.makeSession()
    self.session = session
    loader = MerchantLogoLoader(transport: SubscriptionHTTPDataTransport(
      base: URLSessionHTTPDataTransport(session: session), gate: gate
    ))
  }

  func reset() {
    generation += 1
    session.configuration.urlCache?.removeAllCachedResponses()
    session.invalidateAndCancel()
    session = Self.makeSession()
    loader = MerchantLogoLoader(transport: SubscriptionHTTPDataTransport(
      base: URLSessionHTTPDataTransport(session: session), gate: gate
    ))
  }

  private static func makeSession() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.urlCache = URLCache(memoryCapacity: 10 * 1_024 * 1_024, diskCapacity: 0)
    configuration.httpCookieStorage = nil
    configuration.httpShouldSetCookies = false
    configuration.urlCredentialStorage = nil
    configuration.httpAdditionalHeaders = nil
    return URLSession(configuration: configuration, delegate: RedirectHaltingDelegate(), delegateQueue: nil)
  }
}
