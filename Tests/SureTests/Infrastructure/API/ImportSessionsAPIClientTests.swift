import Foundation
import Testing
@testable import Sure

/// Contract: Sure OpenAPI at the revision pinned in `Docs/SureContractBaseline.md`.
@Suite("Import sessions API")
struct ImportSessionsAPIClientTests {
  private let sessionID = UUID(uuidString: "00000000-0000-4000-8000-000000000901")!

  private func session(status: String = "pending", chunks: [Int] = []) -> String {
    let list = chunks.map {
      """
      {"id":"00000000-0000-4000-8000-00000000091\($0)","sequence":\($0),"client_chunk_id":"key-\($0)",
       "status":"pending","rows_count":2,"summary":{},"error":null,
       "created_at":"2026-11-01T10:00:00Z","updated_at":"2026-11-01T10:00:00Z"}
      """
    }.joined(separator: ",")
    return """
    {"data":{"id":"\(sessionID.uuidString.lowercased())","type":"SureImport","status":"\(status)",
     "client_session_id":"key","expected_chunks":2,"chunks_count":\(chunks.count),
     "summary":{"transactions":{"created":4}},"error":null,"chunks":[\(list)],
     "created_at":"2026-11-01T10:00:00Z","updated_at":"2026-11-01T10:00:00Z"}}
    """
  }

  @Test("Opening a session sends its type, idempotency key and how many parts to expect")
  func create() async throws {
    let stub = HTTPDataTransportStub([try .http(json: session(chunks: [1]), status: 201)])
    let opened = try await ImportSessionsAPIClient(transport: transport(stub))
      .create(clientSessionID: "key", expectedChunks: 2, destination: destination)

    #expect(opened.id == sessionID)
    #expect(opened.status == .pending)
    #expect(opened.expectedChunks == 2)
    #expect(opened.uploadedSequences == [1])
    #expect(opened.summary == ["transactions": ["created": 4]])
    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "POST")
    #expect(request.url?.path == "/api/v1/import_sessions")
    let body = try fields(request)
    #expect(body["type"] as? String == "SureImport")
    #expect(body["client_session_id"] as? String == "key")
    #expect(body["expected_chunks"] as? Int == 2)
    #expect(body.count == 3)
  }

  @Test("A part is sent as JSON with its sequence and chunk identifier")
  func uploadChunk() async throws {
    let stub = HTTPDataTransportStub([try .http(json: session(chunks: [2, 1]), status: 201)])
    let updated = try await ImportSessionsAPIClient(transport: transport(stub))
      .uploadChunk(sessionID: sessionID, sequence: 2, clientChunkID: "key-2", content: "{\"a\":1}\n", destination: destination)

    #expect(updated.uploadedSequences == [1, 2])
    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "POST")
    #expect(request.url?.path == "/api/v1/import_sessions/\(sessionID.uuidString.lowercased())/chunks")
    #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
    let body = try fields(request)
    #expect(body["sequence"] as? Int == 2)
    #expect(body["client_chunk_id"] as? String == "key-2")
    #expect(body["raw_file_content"] as? String == "{\"a\":1}\n")
    #expect(body.count == 3)
  }

  @Test("Publishing posts with no body and expects 202; the status is then read")
  func publishAndFetch() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: session(status: "importing", chunks: [1, 2]), status: 202),
      try .http(json: session(status: "complete", chunks: [1, 2]))
    ])
    let client = ImportSessionsAPIClient(transport: transport(stub))
    let published = try await client.publish(id: sessionID, destination: destination)
    #expect(published.status == .importing)
    let fetched = try await client.fetch(id: sessionID, destination: destination)
    #expect(fetched.status == .complete && fetched.isFinished)

    let requests = await stub.requests()
    #expect(requests.map(\.httpMethod) == ["POST", "GET"])
    #expect(requests[0].url?.path == "/api/v1/import_sessions/\(sessionID.uuidString.lowercased())/publish")
    #expect(requests[0].httpBody == nil)
    #expect(requests[1].url?.path == "/api/v1/import_sessions/\(sessionID.uuidString.lowercased())")
  }

  @Test("Conflicts, refusals and broken answers are told apart")
  func failures() async throws {
    let twice = session(chunks: [1, 1])
    let stub = HTTPDataTransportStub([
      try .http(json: #"{"error":"chunk_conflict"}"#, status: 409),
      try .http(json: #"{"error":"insufficient_scope"}"#, status: 403),
      try .http(json: #"{"error":"max_row_count_exceeded"}"#, status: 422),
      try .http(json: #"{"error":"enqueue_failed"}"#, status: 503),
      try .http(json: session(status: "paused")),
      try .http(json: twice)
    ])
    let client = ImportSessionsAPIClient(transport: transport(stub))
    await #expect(throws: SureAPIError.unexpectedStatus(409)) {
      _ = try await client.uploadChunk(sessionID: sessionID, sequence: 1, clientChunkID: "key-1", content: "x", destination: destination)
    }
    await #expect(throws: SureAPIError.forbidden) { _ = try await client.create(clientSessionID: "key", expectedChunks: 1, destination: destination) }
    await #expect(throws: SureAPIError.validation) { _ = try await client.publish(id: sessionID, destination: destination) }
    await #expect(throws: SureAPIError.server(503)) { _ = try await client.publish(id: sessionID, destination: destination) }
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetch(id: sessionID, destination: destination) }
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetch(id: sessionID, destination: destination) }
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
