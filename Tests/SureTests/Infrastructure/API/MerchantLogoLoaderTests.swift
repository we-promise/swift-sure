import Foundation
import Testing
@testable import Sure

@Suite("Merchant logo privacy and fallback")
struct MerchantLogoLoaderTests {
  @Test("Only absolute anonymous HTTPS URLs are eligible", arguments: [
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

  @Test("Fresh anonymous requests follow safe redirects and permit HTTP caching")
  func anonymousRedirects() async throws {
    let stub = HTTPDataTransportStub([
      try .http(status: 302, headers: ["Location": "https://cdn.example.com/logo.png"]),
      try .http(json: "synthetic-image-bytes", headers: ["Content-Type": "image/png"])
    ])
    let data = try await MerchantLogoLoader(transport: stub).data(for: URL(string: "https://sure.example/logo")!)
    #expect(data == Data("synthetic-image-bytes".utf8))
    let requests = await stub.requests()
    #expect(requests.count == 2)
    #expect(requests.last?.url?.host == "cdn.example.com")
    for request in requests {
      #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
      #expect(request.value(forHTTPHeaderField: "X-Api-Key") == nil)
      #expect(request.value(forHTTPHeaderField: "Cookie") == nil)
      #expect(request.value(forHTTPHeaderField: "Referer") == nil)
      #expect(request.cachePolicy == .useProtocolCachePolicy)
    }
  }

  @Test("Unsafe redirects are rejected before a second request", arguments: [
    "http://cdn.example.com/logo.png", "https://user:password@cdn.example.com/logo.png", "file:///tmp/logo"
  ])
  func rejectsRedirect(_ location: String) async throws {
    let stub = HTTPDataTransportStub([try .http(status: 302, headers: ["Location": location])])
    await #expect(throws: (any Error).self) {
      _ = try await MerchantLogoLoader(transport: stub).data(for: URL(string: "https://sure.example/logo")!)
    }
    #expect(await stub.requests().count == 1)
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
        _ = try await MerchantLogoLoader(transport: stub).data(for: URL(string: "https://sure.example/logo")!)
      }
      #expect(await stub.requests().count == 1)
    }
  }

  @Test("Untrusted cached URLs cannot bypass the loader policy")
  func unsafeInput() async {
    let stub = HTTPDataTransportStub([])
    await #expect(throws: (any Error).self) {
      _ = try await MerchantLogoLoader(transport: stub).data(for: URL(string: "http://sure.example/logo")!)
    }
    #expect(await stub.requests().isEmpty)
  }

  @Test("Redirect loops are bounded")
  func redirectLoop() async throws {
    let result = try HTTPDataTransportStub.Result.http(status: 302, headers: ["Location": "/logo"])
    let stub = HTTPDataTransportStub(Array(repeating: result, count: 6))
    await #expect(throws: (any Error).self) {
      _ = try await MerchantLogoLoader(transport: stub).data(for: URL(string: "https://sure.example/logo")!)
    }
    #expect(await stub.requests().count == 6)
  }
}
