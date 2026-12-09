import Foundation
import Observation
import SureKit

/// A bounded, memory-only image cache, separate from authenticated responses.
/// Replaced on a committed connection change so no image survives logout.
@MainActor
@Observable
final class MerchantLogoAssembly {
  let images = MerchantLogoImageCache()
  private let gate: BackendAccessGate
  private let apiSession: any SureRequestContextProviding
  private var session: URLSession
  private(set) var generation = 0
  private(set) var loader: MerchantLogoLoader

  init(
    gate: BackendAccessGate,
    apiSession: any SureRequestContextProviding,
    cache: URLCache = URLCache(memoryCapacity: 10 * 1_024 * 1_024, diskCapacity: 0)
  ) {
    self.gate = gate
    self.apiSession = apiSession
    let session = Self.makeSession(cache: cache)
    self.session = session
    loader = MerchantLogoLoader(transport: SubscriptionHTTPDataTransport(
      base: URLSessionHTTPDataTransport(session: session), gate: gate
    ), session: apiSession)
  }

  func reset() {
    generation += 1
    images.reset()
    session.configuration.urlCache?.removeAllCachedResponses()
    session.invalidateAndCancel()
    session = Self.makeSession()
    loader = MerchantLogoLoader(transport: SubscriptionHTTPDataTransport(
      base: URLSessionHTTPDataTransport(session: session), gate: gate
    ), session: apiSession)
  }

  private static func makeSession(
    cache: URLCache = URLCache(memoryCapacity: 10 * 1_024 * 1_024, diskCapacity: 0)
  ) -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.urlCache = cache
    configuration.httpCookieStorage = nil
    configuration.httpShouldSetCookies = false
    configuration.urlCredentialStorage = nil
    configuration.httpAdditionalHeaders = nil
    return URLSession(configuration: configuration, delegate: RedirectHaltingDelegate(), delegateQueue: nil)
  }
}
