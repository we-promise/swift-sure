import Foundation
import Testing
@testable import Sure
import SureKit

/// Contract: Sure OpenAPI at the revision pinned in `Docs/SureContractBaseline.md`.
@Suite("Family exports and settings API")
struct FamilyExportsAPIClientTests {
  private let exportID = UUID(uuidString: "00000000-0000-4000-8000-000000000a01")!
  private var downloadPath: String { "/api/v1/family_exports/\(exportID.uuidString.lowercased())/download" }

  private func export(_ number: Int = 1, status: String = "completed", downloadable: Bool = true) -> String {
    """
    {"id":"00000000-0000-4000-8000-000000000a0\(number)","status":"\(status)","filename":"sure_export_\(number).zip",
     "downloadable":\(downloadable),"download_path":\(downloadable ? "\"/api/v1/family_exports/x/download\"" : "null"),
     "file":{"attached":\(downloadable),"byte_size":\(downloadable ? "2048" : "null"),"content_type":\(downloadable ? "\"application/zip\"" : "null")},
     "created_at":"2026-11-0\(number)T10:00:00Z","updated_at":"2026-11-0\(number)T10:05:00Z"}
    """
  }

  private func page(_ number: Int, of total: Int, _ items: [String]) -> String {
    """
    {"data":[\(items.joined(separator: ","))],
     "meta":{"page":\(number),"per_page":1,"total_count":\(total),"total_pages":\(total)}}
    """
  }

  @Test("The list is read across every page")
  func list() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: page(1, of: 2, [export(1)])),
      try .http(json: page(2, of: 2, [export(2, status: "processing", downloadable: false)]))
    ])
    let exports = try await makeClient(stub).fetchAll()

    #expect(exports.map(\.status) == [.completed, .processing])
    #expect(exports.first?.filename == "sure_export_1.zip")
    #expect(exports.first?.byteSize == 2048)
    #expect(exports.map(\.isDownloadable) == [true, false])
    let requests = await stub.requests()
    #expect(requests.first?.url?.path == "/api/v1/family_exports")
    #expect(requests.map { $0.url?.query } == ["page=1&per_page=100", "page=2&per_page=100"])
  }

  @Test("An empty list, a refusal and a broken list")
  func listEdges() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: #"{"data":[],"meta":{"page":1,"per_page":25,"total_count":0,"total_pages":0}}"#),
      try .http(json: #"{"data":[],"meta":{"page":1,"per_page":25,"total_count":0,"total_pages":1}}"#),
      try .http(json: #"{"error":"forbidden"}"#, status: 403),
      try .http(json: #"{"error":"unauthorized"}"#, status: 401),
      try .http(json: page(1, of: 1, [export(1, status: "archived")])),
      try .http(json: #"{"data":[]}"#)
    ])
    let client = makeClient(stub)
    let noPages = try await client.fetchAll()
    let onePage = try await client.fetchAll()
    #expect(noPages.isEmpty && onePage.isEmpty)
    await #expect(throws: SureAPIError.forbidden) { _ = try await client.fetchAll() }
    await #expect(throws: SureAPIError.unauthorized) { _ = try await client.fetchAll() }
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetchAll() }
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetchAll() }
  }

  @Test("Asking for an export posts with no body and expects 202; its status is then read")
  func requestAndFetch() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: #"{"data":\#(export(1, status: "pending", downloadable: false))}"#, status: 202),
      try .http(json: #"{"data":\#(export(1))}"#),
      try .http(json: #"{"error":"not_found"}"#, status: 404),
      try .http(json: #"{"error":"invalid"}"#, status: 422)
    ])
    let client = makeClient(stub)
    let queued = try await client.request()
    #expect(queued.status == .pending && !queued.isFinished)
    let fetched = try await client.fetch(id: exportID)
    #expect(fetched.status == .completed)
    await #expect(throws: SureAPIError.notFound) { _ = try await client.fetch(id: exportID) }
    await #expect(throws: SureAPIError.validation) { _ = try await client.request() }

    let requests = await stub.requests()
    #expect(requests[0].httpMethod == "POST")
    #expect(requests[0].url?.path == "/api/v1/family_exports")
    #expect(requests[0].httpBody == nil)
    #expect(requests[1].httpMethod == "GET")
    #expect(requests[1].url?.path == "/api/v1/family_exports/\(exportID.uuidString.lowercased())")
  }

  @Test("A download reads the redirect, then fetches the file without Sure's credentials")
  func download() async throws {
    let bytes = Data([0x50, 0x4B, 0x03, 0x04])
    let stub = HTTPDataTransportStub([
      try .http(status: 302, headers: ["Location": "https://files.example/blobs/abc/export.zip?sig=1"]),
      .response(data: bytes, response: HTTPURLResponse(
        url: URL(string: "https://files.example/blobs/abc/export.zip?sig=1")!,
        statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil
      )!)
    ])
    let data = try await makeClient(stub).download(id: exportID)

    #expect(data == bytes)
    let requests = await stub.requests()
    #expect(requests.count == 2)
    #expect(requests[0].httpMethod == "GET")
    #expect(requests[0].url?.path == downloadPath)
    #expect(requests[0].value(forHTTPHeaderField: "X-Api-Key") == "secret")
    #expect(requests[1].httpMethod == "GET")
    #expect(requests[1].url?.absoluteString == "https://files.example/blobs/abc/export.zip?sig=1")
    #expect(requests[1].value(forHTTPHeaderField: "X-Api-Key") == nil)
    #expect(requests[1].value(forHTTPHeaderField: "Authorization") == nil)
  }

  @Test("A redirect to a path stays on the Sure server")
  func downloadRelativeRedirect() async throws {
    let stub = HTTPDataTransportStub([
      try .http(status: 302, headers: ["Location": "/rails/active_storage/blobs/abc/export.zip"]),
      try .http(json: "zip")
    ])
    _ = try await makeClient(stub).download(id: exportID)
    #expect(await stub.requests().last?.url?.absoluteString == "https://sure.example/rails/active_storage/blobs/abc/export.zip")
  }

  @Test("An export that is not ready, a redirect that may not be followed, and a file that is gone")
  func downloadFailures() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: #"{"error":"export_not_ready"}"#, status: 409),
      try .http(status: 302, headers: ["Location": "http://files.example/export.zip"]),
      try .http(status: 302),
      try .http(json: #"{"error":"not_found"}"#, status: 404),
      try .http(status: 302, headers: ["Location": "https://files.example/export.zip"]),
      try .http(status: 403),
      try .http(status: 302, headers: ["Location": "https://files.example/export.zip"]),
      .failure(URLError(.notConnectedToInternet))
    ])
    let client = makeClient(stub)
    await #expect(throws: SureAPIError.unexpectedStatus(409)) { _ = try await client.download(id: exportID) }
    await #expect(throws: SureAPIError.invalidResponse) { _ = try await client.download(id: exportID) }
    await #expect(throws: SureAPIError.invalidResponse) { _ = try await client.download(id: exportID) }
    await #expect(throws: SureAPIError.notFound) { _ = try await client.download(id: exportID) }
    await #expect(throws: SureAPIError.unexpectedStatus(403)) { _ = try await client.download(id: exportID) }
    await #expect(throws: SureAPIError.transport) { _ = try await client.download(id: exportID) }
    // The two refused redirects never led to a second request.
    #expect(await stub.requests().count == 8)
  }

  @Test("Where a redirect may lead")
  func redirectDestinations() throws {
    let request = URL(string: "https://sure.example/api/v1/family_exports/1/download")!
    func destination(_ location: String?, from url: URL = request) -> String? {
      let response = HTTPURLResponse(url: url, statusCode: 302, httpVersion: nil,
        headerFields: location.map { ["Location": $0] })!
      return RedirectLocationHTTPDataTransport.destination(of: response, for: url)?.absoluteString
    }
    #expect(destination("https://s3.example/a.zip") == "https://s3.example/a.zip")
    #expect(destination("/blobs/a.zip") == "https://sure.example/blobs/a.zip")
    #expect(destination("http://s3.example/a.zip") == nil)
    #expect(destination("https://user:pass@s3.example/a.zip") == nil)
    #expect(destination("file:///etc/passwd") == nil)
    #expect(destination("") == nil)
    #expect(destination(nil) == nil)
    let demo = URL(string: "https://demo.sure.am/api/v1/family_exports/1/download")!
    let hosted = URL(string: "https://app.sure.am/api/v1/family_exports/1/download")!
    #expect(destination("/blobs/a.zip", from: demo) == "https://demo.sure.am/blobs/a.zip")
    #expect(destination("https://app.sure.am/blobs/a.zip", from: demo) == nil)
    #expect(destination("https://s3.example/a.zip", from: demo) == nil)
    #expect(destination("https://app.sure.am/blobs/a.zip") == "https://app.sure.am/blobs/a.zip")
    #expect(destination("https://s3.example/a.zip", from: hosted) == "https://s3.example/a.zip")
    let local = URL(string: "http://localhost:3000/api/v1/family_exports/1/download")!
    #expect(destination("/blobs/a.zip", from: local) == "http://localhost:3000/blobs/a.zip")
    #expect(destination("http://localhost:4000/a.zip", from: local) == nil)
  }

  @Test("Anything that is not a redirect passes through untouched")
  func redirectPassThrough() async throws {
    let stub = HTTPDataTransportStub([try .http(json: #"{"ok":true}"#)])
    let (data, _) = try await RedirectLocationHTTPDataTransport(base: stub)
      .data(for: URLRequest(url: URL(string: "https://sure.example/x")!))
    #expect(String(data: data, encoding: .utf8) == #"{"ok":true}"#)
  }

  @Test("Family settings map the currency, date format and month start")
  func familySettings() async throws {
    let json = """
    {"id":"00000000-0000-4000-8000-000000000b01","name":"Home","currency":"EUR","locale":"en",
     "date_format":"%d.%m.%Y","country":"DE","timezone":"Europe/Berlin","month_start_day":25,
     "moniker":"Family","default_account_sharing":"shared","custom_enabled_currencies":false,
     "enabled_currencies":["EUR","USD"],"created_at":"2026-01-01T10:00:00Z","updated_at":"2026-01-01T10:00:00Z"}
    """
    let stub = HTTPDataTransportStub([
      try .http(json: json),
      try .http(json: #"{"error":"insufficient_scope"}"#, status: 403),
      try .http(json: json.replacingOccurrences(of: "\"month_start_day\":25", with: "\"month_start_day\":31")),
      try .http(json: #"{"id":"00000000-0000-4000-8000-000000000b01"}"#)
    ])
    let client = FamilySettingsAPIClient(transport: transport(stub))
    let settings = try await client.fetch()

    #expect(settings.name == "Home")
    #expect(settings.currency == "EUR")
    #expect(settings.dateFormat == "%d.%m.%Y")
    #expect(settings.monthStartDay == 25)
    #expect(settings.enabledCurrencies == ["EUR", "USD"])
    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "GET")
    #expect(request.url?.path == "/api/v1/family_settings")
    await #expect(throws: SureAPIError.forbidden) { _ = try await client.fetch() }
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetch() }
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetch() }
  }

  private func makeClient(_ stub: HTTPDataTransportStub) -> FamilyExportsAPIClient {
    FamilyExportsAPIClient(
      transport: transport(stub),
      redirects: transport(RedirectLocationHTTPDataTransport(base: stub)),
      files: stub
    )
  }

  private func transport(_ dataTransport: any HTTPDataTransport) -> SureAPITransport {
    SureAPITransport(
      baseURL: URL(string: "https://sure.example")!, dataTransport: dataTransport,
      authorizer: HeaderRequestAuthorizer(name: "X-Api-Key", value: "secret")
    )
  }
}
