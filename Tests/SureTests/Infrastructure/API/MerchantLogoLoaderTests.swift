import Foundation
import Testing
import SureKit
@testable import Sure

@Suite("Merchant logo privacy and fallback")
struct MerchantLogoLoaderTests {
  @Test("Only absolute credential-free HTTPS URL strings are retained", arguments: [
    "http://example.com/logo.png", "file:///tmp/logo.png", "data:image/png;base64,YQ==",
    "//example.com/logo.png", "/logo.png", "https://user:secret@example.com/logo.png",
    "https://example.com/logo.png#fragment", "", "not a URL"
  ])
  func rejectsUnsafeURLs(_ raw: String) {
    #expect(MerchantLogoURL.parse(raw) == nil)
  }

  @Test("Both merchant DTOs decode optional nullable logo fields")
  func optionalFields() throws {
    for suffix in ["", ",\"logo_url\":null", ",\"logo_url\":\"https://images.example.com/logo.png\""] {
      let json = """
      {"id":"00000000-0000-4000-8000-000000000501","name":"Cafe","type":"FamilyMerchant"\(suffix)}
      """
      let detail = try JSONDecoder().decode(MerchantDetailDTO.self, from: Data(json.utf8))
      let nested = try JSONDecoder().decode(TransactionCollectionDTO.MerchantDTO.self, from: Data(json.utf8))
      #expect(detail.logoURL == nested.logoURL)
      #expect((detail.logoURL != nil) == suffix.contains("https"))
    }
  }

  @Test("Bad status and non-images fail without retries")
  func failures() async throws {
    for result in [
      try HTTPDataTransportStub.Result.http(json: "not an image", headers: ["Content-Type": "text/html"]),
      try .http(status: 404, headers: ["Content-Type": "image/png"]),
      try .http(headers: ["Content-Type": "image/png"]),
      .failure(URLError(.cancelled))
    ] {
      let stub = HTTPDataTransportStub([result])
      await #expect(throws: (any Error).self) {
        _ = try await MerchantLogoLoader(transport: stub, session: makeSession()).data(for: logoURL)
      }
      #expect(await stub.requests().count == 1)
    }
  }

  private func makeSession() throws -> SureSession {
    SureSession(context: try SureRequestContext(
      baseURL: URL(string: "https://sure.example")!, authorization: .apiKey("test-key")
    ))
  }

  @Test("No committed connection means no artwork request")
  func disconnected() async throws {
    let session = try makeSession()
    await session.clearContext()
    let stub = HTTPDataTransportStub([])
    await #expect(throws: (any Error).self) {
      _ = try await MerchantLogoLoader(transport: stub, session: session).data(for: logoURL)
    }
    #expect(await stub.requests().isEmpty)
  }

  private var logoURL: URL {
    URL(string: "https://sure.example/api/v1/merchants/00000000-0000-4000-8000-000000000501/logo?v=checksum")!
  }

  @Test("Uploaded logos use the committed API key or bearer token")
  func authenticatedLogo() async throws {
    for authorization in [SureRequestAuthorization.apiKey("test-key"), .bearer("test-token")] {
      let session = SureSession(context: try SureRequestContext(
        baseURL: URL(string: "https://sure.example")!, authorization: authorization
      ))
      let stub = HTTPDataTransportStub([try .http(json: "image", headers: ["Content-Type": "image/webp"])])
      _ = try await MerchantLogoLoader(transport: stub, session: session).data(for: logoURL)
      let request = try #require(await stub.requests().first)
      #expect(request.url == logoURL)
      #expect(request.value(forHTTPHeaderField: "Accept") == "image/*")
      #expect(request.value(forHTTPHeaderField: "Cookie") == nil)
      #expect(request.value(forHTTPHeaderField: "Referer") == nil)
      #expect(request.cachePolicy == .useProtocolCachePolicy)
      switch authorization {
      case .apiKey:
        #expect(request.value(forHTTPHeaderField: "X-Api-Key") == "test-key")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
      case .bearer:
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
        #expect(request.value(forHTTPHeaderField: "X-Api-Key") == nil)
      }
    }
  }

  @Test("No request is sent outside the committed origin and exact logo route", arguments: [
    "https://cdn.brandfetch.io/example.com/icon",
    "http://sure.example/api/v1/merchants/00000000-0000-4000-8000-000000000501/logo",
    "https://cdn.example/api/v1/merchants/00000000-0000-4000-8000-000000000501/logo",
    "https://sure.example:444/api/v1/merchants/00000000-0000-4000-8000-000000000501/logo",
    "https://sure.example.evil.example/api/v1/merchants/00000000-0000-4000-8000-000000000501/logo",
    "https://sure.example/api/v1/merchants/not-a-uuid/logo",
    "https://sure.example/api/v1/merchants/00000000-0000-4000-8000-000000000501/logo/extra",
    "https://sure.example/api/v1/merchants/00000000-0000-4000-8000-000000000501/%6cogo",
    "https://sure.example/other.png"
  ])
  func credentialsStayOnLogoRoute(_ raw: String) async throws {
    let session = SureSession(context: try SureRequestContext(
      baseURL: URL(string: "https://sure.example")!, authorization: .apiKey("test-key")
    ))
    let stub = HTTPDataTransportStub([try .http(json: "image", headers: ["Content-Type": "image/png"])])
    await #expect(throws: (any Error).self) {
      _ = try await MerchantLogoLoader(transport: stub, session: session).data(for: URL(string: raw)!)
    }
    #expect(await stub.requests().isEmpty)
  }

  @Test("Configured base paths and default HTTPS ports are respected")
  func basePath() {
    let server = URL(string: "https://sure.example/sure")!
    let path = "/api/v1/merchants/00000000-0000-4000-8000-000000000501/logo"
    #expect(MerchantLogoLoader.isUploadedLogo(URL(string: "https://sure.example:443/sure" + path)!, server: server))
    #expect(!MerchantLogoLoader.isUploadedLogo(URL(string: "https://sure.example" + path)!, server: server))
    #expect(!MerchantLogoLoader.isUploadedLogo(URL(string: "http://sure.example/sure" + path)!, server: server))
  }

  @Test("Authenticated redirects and authorization failures return to the category-symbol fallback", arguments: [301, 302, 303, 307, 308, 401, 403])
  func authenticatedFailures(_ status: Int) async throws {
    let session = SureSession(context: try SureRequestContext(
      baseURL: URL(string: "https://sure.example")!, authorization: .bearer("test-token")
    ))
    let stub = HTTPDataTransportStub([try .http(status: status, headers: ["Location": "https://cdn.example/logo.png"])])
    await #expect(throws: (any Error).self) {
      _ = try await MerchantLogoLoader(transport: stub, session: session).data(for: logoURL)
    }
    #expect(await stub.requests().count == 1)
  }

  @Test("A response completing after logout is discarded")
  func staleResponse() async throws {
    let session = SureSession(context: try SureRequestContext(
      baseURL: URL(string: "https://sure.example")!, authorization: .apiKey("test-key")
    ))
    let transport = LogoutDuringLogoRequest(session: session)
    await #expect(throws: CancellationError.self) {
      _ = try await MerchantLogoLoader(transport: transport, session: session).data(for: logoURL)
    }
  }

  @Test("Authenticated image requests retain the subscription gate")
  func subscriptionGate() async throws {
    let session = SureSession(context: try SureRequestContext(
      baseURL: URL(string: "https://sure.example")!, authorization: .apiKey("test-key")
    ))
    let stub = HTTPDataTransportStub([])
    let transport = SubscriptionHTTPDataTransport(base: stub, gate: BackendAccessGate())
    await #expect(throws: BackendAccessError.self) {
      _ = try await MerchantLogoLoader(transport: transport, session: session).data(for: logoURL)
    }
    #expect(await stub.requests().isEmpty)
  }

  @Test("Logout and connection changes synchronously clear the image cache")
  @MainActor
  func logoutClearsCache() async throws {
    let cache = URLCache(memoryCapacity: 1_024 * 1_024, diskCapacity: 0)
    let session = SureSession(context: try SureRequestContext(
      baseURL: URL(string: "https://sure.example")!, authorization: .apiKey("test-key")
    ))
    let assembly = MerchantLogoAssembly(gate: BackendAccessGate(), apiSession: session, cache: cache)
    #expect(try await assembly.images.load(logoURL, using: LogoBytesLoader()) != nil)
    let lifecycle = ApplicationConnectionLifecycle()
    lifecycle.clearMerchantLogos = { assembly.reset() }
    let request = URLRequest(url: logoURL)
    let response = HTTPURLResponse(url: logoURL, statusCode: 200, httpVersion: nil,
      headerFields: ["Content-Type": "image/webp", "Cache-Control": "private, max-age=60"])!
    cache.storeCachedResponse(CachedURLResponse(response: response, data: Data("image".utf8)), for: request)
    #expect(cache.cachedResponse(for: request) != nil)
    await lifecycle.prepareForLogout()
    #expect(cache.cachedResponse(for: request) == nil)
    #expect(assembly.generation == 1)
    #expect(assembly.images.image(for: logoURL) == nil)
    #expect(try await assembly.images.load(logoURL, using: LogoBytesLoader()) != nil)
    await lifecycle.prepareForConnectionChange()
    #expect(assembly.generation == 2)
    #expect(assembly.images.image(for: logoURL) == nil)
  }

}


private struct LogoutDuringLogoRequest: HTTPDataTransport {
  let session: SureSession

  func data(for request: URLRequest) async throws -> (Data, URLResponse) {
    await session.clearContext()
    let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil,
      headerFields: ["Content-Type": "image/webp"])!
    return (Data("image".utf8), response)
  }
}
