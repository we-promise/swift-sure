import Foundation
import Testing
@testable import Sure

/// Contract: Sure OpenAPI at the revision pinned in `Docs/SureContractBaseline.md`.
@Suite("Imports API")
struct ImportsAPIClientTests {
  private let importID = UUID(uuidString: "00000000-0000-4000-8000-000000000701")!
  private let accountID = UUID(uuidString: "00000000-0000-4000-8000-000000000101")!

  private func summary(_ number: Int, status: String = "complete") -> String {
    """
    {"id":"00000000-0000-4000-8000-00000000070\(number)","type":"TransactionImport","status":"\(status)",
     "created_at":"2026-11-0\(number)T10:00:00Z","updated_at":"2026-11-0\(number)T10:05:00Z",
     "account_id":"\(accountID.uuidString.lowercased())","rows_count":12,"error":null,
     "status_detail":{"uploaded":true,"configured":true,"terminal":true}}
    """
  }

  private func page(_ number: Int, of total: Int, _ items: [String]) -> String {
    """
    {"data":[\(items.joined(separator: ","))],
     "meta":{"current_page":\(number),"next_page":null,"prev_page":null,"total_pages":\(total),
             "total_count":\(total),"per_page":1}}
    """
  }

  private var detailJSON: String {
    """
    {"data":{"id":"\(importID.uuidString.lowercased())","type":"TransactionImport","status":"importing",
     "created_at":"2026-11-01T10:00:00Z","updated_at":"2026-11-01T10:05:00Z","account_id":null,"error":null,
     "status_detail":{"uploaded":true,"configured":true,"terminal":false,"cleaned":true,"publishable":false,"revertable":false},
     "configuration":{"date_col_label":"Date","date_format":"%Y-%m-%d"},
     "stats":{"rows_count":12,"valid_rows_count":10,"invalid_rows_count":2,"mappings_count":3,"unassigned_mappings_count":1}}}
    """
  }

  @Test("The list is read across every page")
  func list() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: page(1, of: 2, [summary(1)])),
      try .http(json: page(2, of: 2, [summary(2, status: "revert_failed")]))
    ])
    let imports = try await ImportsAPIClient(transport: transport(stub)).fetchAll()

    #expect(imports.map(\.status) == [.complete, .revertFailed])
    #expect(imports.first?.typeName == "TransactionImport")
    #expect(imports.first?.rowsCount == 12)
    #expect(imports.first?.accountID == accountID)
    #expect(imports.first?.isTerminal == true)
    let requests = await stub.requests()
    #expect(requests.map(\.httpMethod) == ["GET", "GET"])
    #expect(requests.first?.url?.path == "/api/v1/imports")
    #expect(requests.map { $0.url?.query } == ["page=1&per_page=100", "page=2&per_page=100"])
  }

  @Test("An empty list is one empty page, with or without a page count")
  func emptyList() async throws {
    for pages in [0, 1] {
      let json = #"{"data":[],"meta":{"current_page":1,"total_pages":\#(pages),"total_count":0,"per_page":100}}"#
      let stub = HTTPDataTransportStub([try .http(json: json)])
      let imports = try await ImportsAPIClient(transport: transport(stub)).fetchAll()
      #expect(imports.isEmpty)
    }
  }

  @Test("A page that is not the one asked for, or a status Sure never documents, is malformed")
  func malformedList() async throws {
    let shifted = #"{"data":[],"meta":{"current_page":2,"total_pages":1,"total_count":0,"per_page":100}}"#
    let unknown = page(1, of: 1, [summary(1, status: "paused")])
    for json in [shifted, unknown, #"{"data":[]}"#] {
      let stub = HTTPDataTransportStub([try .http(json: json)])
      await #expect(throws: SureAPIError.decoding) {
        _ = try await ImportsAPIClient(transport: transport(stub)).fetchAll()
      }
    }
  }

  @Test("One import maps its status and row counts")
  func detail() async throws {
    let stub = HTTPDataTransportStub([try .http(json: detailJSON)])
    let detail = try await ImportsAPIClient(transport: transport(stub)).fetch(id: importID)

    #expect(detail.record.status == .importing)
    #expect(detail.stats == ImportDetail.Stats(rows: 12, validRows: 10, invalidRows: 2, mappings: 3, unassignedMappings: 1))
    #expect(detail.isCleaned && !detail.isPublishable && !detail.isRevertable)
    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "GET")
    #expect(request.url?.path == "/api/v1/imports/\(importID.uuidString.lowercased())")
  }

  @Test("A missing import is reported as not found")
  func detailMissing() async throws {
    let stub = HTTPDataTransportStub([try .http(json: #"{"error":"not_found"}"#, status: 404)])
    await #expect(throws: SureAPIError.notFound) {
      _ = try await ImportsAPIClient(transport: transport(stub)).fetch(id: importID)
    }
  }

  @Test("Rows are read a page at a time with their errors")
  func rows() async throws {
    let json = """
    {"data":[{"id":"00000000-0000-4000-8000-000000000801","row_number":3,"valid":false,
      "errors":["Date is invalid"],
      "fields":{"account":"Checking","date":"31/31/2026","amount":"-4.50","currency":"USD","name":"Cafe","category":null},
      "mappings":{}}],
     "meta":{"current_page":2,"next_page":3,"prev_page":1,"total_pages":3,"total_count":201,"per_page":100}}
    """
    let stub = HTTPDataTransportStub([try .http(json: json)])
    let page = try await ImportsAPIClient(transport: transport(stub)).fetchRows(id: importID, page: 2)

    #expect(page.page == 2 && page.totalPages == 3 && page.totalCount == 201)
    let row = try #require(page.rows.first)
    #expect(row.number == 3 && !row.isValid)
    #expect(row.errors == ["Date is invalid"])
    #expect(row.amount == "-4.50" && row.name == "Cafe" && row.category == nil)
    let request = try #require(await stub.requests().first)
    #expect(request.url?.path == "/api/v1/imports/\(importID.uuidString.lowercased())/rows")
    #expect(request.url?.query == "page=2&per_page=100")
  }

  @Test("Rows without their required fields, or refused, fail")
  func rowsFailures() async throws {
    let malformed = #"{"data":[{"id":"00000000-0000-4000-8000-000000000801","valid":true}],"meta":{"current_page":1,"total_pages":1,"total_count":1,"per_page":100}}"#
    let stub = HTTPDataTransportStub([
      try .http(json: malformed),
      try .http(json: #"{"error":"insufficient_scope"}"#, status: 403)
    ])
    let client = ImportsAPIClient(transport: transport(stub))
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetchRows(id: importID, page: 1) }
    await #expect(throws: SureAPIError.forbidden) { _ = try await client.fetchRows(id: importID, page: 1) }
  }

  @Test("A check sends the file and its settings as JSON, and never asks to publish")
  func preflight() async throws {
    let json = """
    {"data":{"type":"TransactionImport","valid":false,
      "content":{"filename":"upload.csv","content_type":"text/csv","byte_size":42},
      "stats":{"rows_count":2},
      "headers":["Date","Amount","Description"],"required_headers":["Date","Amount"],
      "missing_required_headers":["Amount"],
      "errors":[{"code":"missing_required_headers","message":"Missing required columns"}],
      "warnings":["Some rows are blank"]}}
    """
    let stub = HTTPDataTransportStub([try .http(json: json)])
    var draft = ImportDraft(kind: .transactions, content: "Date,Amount\n2026-01-02,-4.50\n", accountID: accountID)
    draft.columns.date = "Date"
    draft.dateFormat = "%Y-%m-%d"
    draft.numberFormat = .dotThousandsCommaDecimal
    draft.signage = .inflowsNegative
    draft.separator = .semicolon
    let check = try await ImportsAPIClient(transport: transport(stub)).preflight(draft, destination: destination)

    #expect(!check.isValid)
    #expect(check.rowsCount == 2)
    #expect(check.headers == ["Date", "Amount", "Description"])
    #expect(check.missingRequiredHeaders == ["Amount"])
    #expect(check.problems == [ImportCheck.Problem(code: "missing_required_headers", message: "Missing required columns")])
    #expect(check.warnings == ["Some rows are blank"])

    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "POST")
    #expect(request.url?.path == "/api/v1/imports/preflight")
    #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
    let body = try fields(request)
    #expect(body["raw_file_content"] as? String == draft.content)
    #expect(body["type"] as? String == "TransactionImport")
    #expect(body["account_id"] as? String == accountID.uuidString.lowercased())
    #expect(body["date_col_label"] as? String == "Date")
    #expect(body["date_format"] as? String == "%Y-%m-%d")
    #expect(body["number_format"] as? String == "1.234,56")
    #expect(body["signage_convention"] as? String == "inflows_negative")
    #expect(body["col_sep"] as? String == ";")
    #expect(body["publish"] == nil)
    #expect(body["amount_col_label"] == nil)
  }

  @Test("A Sure export is checked without any CSV settings")
  func preflightSureExport() async throws {
    let json = """
    {"data":{"type":"SureImport","valid":true,
      "content":{"filename":"upload.ndjson","content_type":"application/x-ndjson","byte_size":10},
      "stats":{"rows_count":3,"valid_rows_count":3,"invalid_rows_count":0,"entity_counts":{"accounts":1}},
      "errors":[],"warnings":[]}}
    """
    let stub = HTTPDataTransportStub([try .http(json: json)])
    var draft = ImportDraft(kind: .sure, content: "{}\n", accountID: accountID)
    draft.columns.date = "Date"
    let check = try await ImportsAPIClient(transport: transport(stub)).preflight(draft, destination: destination)

    #expect(check.isValid && check.validRowsCount == 3 && check.invalidRowsCount == 0)
    #expect(check.headers.isEmpty)
    let body = try fields(try #require(await stub.requests().first))
    #expect(body.keys.sorted() == ["raw_file_content", "type"])
    #expect(body["type"] as? String == "SureImport")
  }

  @Test("A file Sure cannot read is a validation failure; a broken answer is malformed")
  func preflightFailures() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: #"{"error":"invalid_content","message":"Malformed CSV"}"#, status: 422),
      try .http(json: #"{"data":{"type":"TransactionImport","valid":true}}"#)
    ])
    let client = ImportsAPIClient(transport: transport(stub))
    let draft = ImportDraft(kind: .transactions, content: "x")
    await #expect(throws: SureAPIError.validation) { _ = try await client.preflight(draft, destination: destination) }
    await #expect(throws: SureAPIError.decoding) { _ = try await client.preflight(draft, destination: destination) }
  }

  @Test("Creating uploads the file and asks Sure to start at once")
  func create() async throws {
    let stub = HTTPDataTransportStub([try .http(json: detailJSON, status: 201)])
    var draft = ImportDraft(kind: .transactions, content: "Date,Amount\n", accountID: accountID)
    draft.columns = ImportDraft.Columns(date: "Date", amount: "Amount", name: "Payee", category: "Cat",
      tags: "Tags", notes: "Memo", account: "Acct", currency: "Cur")
    let detail = try await ImportsAPIClient(transport: transport(stub)).create(draft, destination: destination)

    #expect(detail.record.id == importID)
    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "POST")
    #expect(request.url?.path == "/api/v1/imports")
    let body = try fields(request)
    #expect(body["publish"] as? String == "true")
    #expect(body["raw_file_content"] as? String == "Date,Amount\n")
    #expect(body["amount_col_label"] as? String == "Amount")
    #expect(body["name_col_label"] as? String == "Payee")
    #expect(body["category_col_label"] as? String == "Cat")
    #expect(body["tags_col_label"] as? String == "Tags")
    #expect(body["notes_col_label"] as? String == "Memo")
    #expect(body["account_col_label"] as? String == "Acct")
    #expect(body["currency_col_label"] as? String == "Cur")
    #expect(body["date_format"] == nil)
  }

  @Test("A refused or half-finished create is told apart")
  func createFailures() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: #"{"error":"validation_failed","import_id":"00000000-0000-4000-8000-000000000701"}"#, status: 422),
      try .http(json: #"{"error":"publish_failed","import_id":"00000000-0000-4000-8000-000000000701"}"#, status: 500),
      try .http(json: #"{"error":"insufficient_scope"}"#, status: 403),
      try .http(json: #"{"data":{"id":"nope"}}"#, status: 201)
    ])
    let client = ImportsAPIClient(transport: transport(stub))
    let draft = ImportDraft(kind: .transactions, content: "x")
    await #expect(throws: SureAPIError.validation) { _ = try await client.create(draft, destination: destination) }
    await #expect(throws: SureAPIError.server(500)) { _ = try await client.create(draft, destination: destination) }
    await #expect(throws: SureAPIError.forbidden) { _ = try await client.create(draft, destination: destination) }
    await #expect(throws: SureAPIError.decoding) { _ = try await client.create(draft, destination: destination) }
  }

  @Test("The transport refuses all upload steps under a different server or family", arguments: [true, false])
  func mismatchedDestination(_ sameServer: Bool) async throws {
    let current = try SureRequestContext(
      baseURL: sameServer ? destination.serverURL : URL(string: "https://demo.sure.am")!,
      authorization: nil, connectionID: sameServer ? "other" : destination.connectionID)
    let stub = HTTPDataTransportStub([])
    let transport = SureAPITransport(session: SureSession(context: current), dataTransport: stub)
    let draft = ImportDraft(kind: .transactions, content: "Date,Amount\n2026-01-01,1\n")
    let files = ImportsAPIClient(transport: transport)
    let parts = ImportSessionsAPIClient(transport: transport)
    await #expect(throws: CancellationError.self) { try await files.preflight(draft, destination: destination) }
    await #expect(throws: CancellationError.self) { try await files.create(draft, destination: destination) }
    await #expect(throws: CancellationError.self) {
      try await parts.create(clientSessionID: "sample", expectedChunks: 1, destination: destination)
    }
    await #expect(throws: CancellationError.self) {
      try await parts.uploadChunk(sessionID: importID, sequence: 1, clientChunkID: "sample-1",
        content: "{}", destination: destination)
    }
    await #expect(throws: CancellationError.self) { try await parts.publish(id: importID, destination: destination) }
    await #expect(throws: CancellationError.self) { try await parts.fetch(id: importID, destination: destination) }
    #expect(await stub.requests().isEmpty)
  }

  @Test("Authorization recovery cannot forward a reviewed file to a new login")
  func recoveryChangesDestination() async throws {
    let context = try SureRequestContext(baseURL: destination.serverURL, authorization: nil, connectionID: destination.connectionID)
    let session = SureSession(context: context)
    let stub = HTTPDataTransportStub([try .http(status: 401)])
    let refresh = UploadRecovery(session: session)
    let files = ImportsAPIClient(transport: SureAPITransport(session: session, dataTransport: stub, unauthorizedRecovery: refresh))
    let draft = ImportDraft(kind: .transactions, content: "Date,Amount\n2026-01-01,1\n")
    await #expect(throws: CancellationError.self) { try await files.preflight(draft, destination: destination) }
    #expect(await stub.requests().count == 1)
  }

  private struct UploadRecovery: UnauthorizedRequestRecovering {
    let session: SureSession

    func recoverUnauthorizedRequest(for context: SureRequestContext) async throws -> SureRequestContext? {
      let other = try SureRequestContext(baseURL: context.baseURL, authorization: nil, connectionID: "new")
      await session.replaceContext(with: other)
      return other
    }
  }

  private let destination = UploadDestination(serverURL: URL(string: "https://sure.example")!, connectionID: "fixture")

  private func transport(_ stub: HTTPDataTransportStub) -> SureAPITransport {
    let context = try! SureRequestContext(baseURL: destination.serverURL, authorization: nil,
      connectionID: destination.connectionID)
    return SureAPITransport(session: SureSession(context: context), dataTransport: stub)
  }

  private func fields(_ request: URLRequest) throws -> [String: Any] {
    let body = try #require(request.httpBody)
    return try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
  }
}
