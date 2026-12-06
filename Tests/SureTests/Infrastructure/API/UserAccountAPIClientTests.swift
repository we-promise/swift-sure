import Foundation
import Testing
@testable import Sure
import SureKit

/// Contract: `PATCH /api/v1/auth/enable_ai`, `DELETE /api/v1/users/reset`,
/// `GET /api/v1/users/reset/status` and `DELETE /api/v1/users/me` in the Sure
/// OpenAPI at the revision pinned in `Docs/SureContractBaseline.md`. Fixtures
/// are inline and made up; no request here reaches a server.
@Suite("User account API")
struct UserAccountAPIClientTests {
  private static let family = "00000000-0000-4000-8000-00000000f001"

  @Test("Turning AI on is a PATCH with no body, and returns what Sure now says")
  func enableAI() async throws {
    let stub = HTTPDataTransportStub([try .http(json: """
      {"user":{"id":"00000000-0000-4000-8000-00000000a001","email":"person@example.com",
       "first_name":null,"last_name":null,"ui_layout":"dashboard","ai_enabled":true}}
      """)])
    #expect(try await client(stub).enableAI())

    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "PATCH")
    #expect(request.url?.path == "/api/v1/auth/enable_ai")
    #expect(request.url?.query == nil)
    #expect(request.httpBody == nil)
  }

  @Test("An answer that AI is still off is passed on, not turned into success")
  func enableAIStillOff() async throws {
    let stub = HTTPDataTransportStub([try .http(json: #"{"user":{"ai_enabled":false}}"#)])
    #expect(try await client(stub).enableAI() == false)
  }

  @Test("An AI answer without the setting is malformed")
  func enableAIMalformed() async throws {
    let stub = HTTPDataTransportStub([try .http(json: #"{"user":{"email":"person@example.com"}}"#)])
    await #expect(throws: SureAPIError.decoding) { try await client(stub).enableAI() }
  }

  @Test("A key without write scope cannot turn AI on")
  func enableAIForbidden() async throws {
    let stub = HTTPDataTransportStub([try .http(json: #"{"error":"insufficient_scope"}"#, status: 403)])
    do {
      _ = try await client(stub).enableAI()
      Issue.record("Expected a failure")
    } catch {
      #expect(DataFailure(error) == .authorization)
    }
  }

  @Test("A reset is a DELETE that Sure queues")
  func startReset() async throws {
    let stub = HTTPDataTransportStub([try .http(json: """
      {"message":"Account reset has been initiated","status":"queued","job_id":"job-123",
       "family_id":"\(Self.family)","status_url":"/api/v1/users/reset/status"}
      """)])
    try await client(stub).startReset()

    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "DELETE")
    #expect(request.url?.path == "/api/v1/users/reset")
    #expect(request.httpBody == nil)
  }

  @Test("A reset answer without its required fields is not taken as started")
  func startResetMalformed() async throws {
    for json in [#"{"message":"ok"}"#,
                 #"{"message":"ok","status":"done","job_id":"j","family_id":"\#(Self.family)","status_url":"/s"}"#] {
      let stub = HTTPDataTransportStub([try .http(json: json)])
      await #expect(throws: SureAPIError.decoding) { try await client(stub).startReset() }
    }
  }

  @Test("A reset needs an admin, and says when Sure could not queue it")
  func startResetFailures() async throws {
    let forbidden = HTTPDataTransportStub([try .http(json: #"{"error":"forbidden"}"#, status: 403)])
    await #expect(throws: SureAPIError.forbidden) { try await client(forbidden).startReset() }
    let failed = HTTPDataTransportStub([try .http(json: #"{"error":"reset_enqueue_failed"}"#, status: 500)])
    await #expect(throws: SureAPIError.server(500)) { try await client(failed).startReset() }
    let unauthorized = HTTPDataTransportStub([try .http(json: #"{"error":"unauthorized"}"#, status: 401)])
    await #expect(throws: SureAPIError.unauthorized) { try await client(unauthorized).startReset() }
  }

  @Test("Reset status adds up what is left and takes Sure's word on completion")
  func resetStatus() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: """
        {"status":"data_remaining","family_id":"\(Self.family)","reset_complete":false,
         "counts":{"accounts":2,"transactions":40,"categories":0,"tags":3}}
        """),
      try .http(json: """
        {"status":"complete","family_id":"\(Self.family)","reset_complete":true,
         "counts":{"accounts":0,"transactions":0,"categories":0,"tags":0}}
        """)
    ])
    #expect(try await client(stub).resetStatus() == AccountResetStatus(isComplete: false, remaining: 45))
    #expect(try await client(stub).resetStatus() == AccountResetStatus(isComplete: true, remaining: 0))

    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "GET")
    #expect(request.url?.path == "/api/v1/users/reset/status")
  }

  @Test("Reset status that is incomplete or impossible is malformed", arguments: [
    #"{"status":"complete","family_id":"00000000-0000-4000-8000-00000000f001","counts":{}}"#,
    #"{"status":"complete","family_id":"00000000-0000-4000-8000-00000000f001","reset_complete":true}"#,
    #"{"status":"paused","family_id":"00000000-0000-4000-8000-00000000f001","reset_complete":false,"counts":{}}"#,
    #"{"status":"data_remaining","family_id":"00000000-0000-4000-8000-00000000f001","reset_complete":false,"counts":{"accounts":-1}}"#,
    #"{"status":"data_remaining","family_id":"00000000-0000-4000-8000-00000000f001","reset_complete":false,"counts":{"accounts":"two"}}"#
  ])
  func resetStatusMalformed(_ json: String) async throws {
    let stub = HTTPDataTransportStub([try .http(json: json)])
    await #expect(throws: SureAPIError.decoding) { try await client(stub).resetStatus() }
  }

  @Test("Reset status is refused for someone who is not an admin")
  func resetStatusForbidden() async throws {
    let stub = HTTPDataTransportStub([try .http(json: #"{"error":"forbidden"}"#, status: 403)])
    await #expect(throws: SureAPIError.forbidden) { try await client(stub).resetStatus() }
  }

  @Test("Deleting the account is a DELETE on the signed-in user")
  func deleteAccount() async throws {
    let stub = HTTPDataTransportStub([try .http(json: #"{"message":"Account has been deleted"}"#)])
    try await client(stub).deleteAccount()

    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "DELETE")
    #expect(request.url?.path == "/api/v1/users/me")
    #expect(request.httpBody == nil)
  }

  @Test("A deletion is confirmed only by Sure's documented answer")
  func deleteAccountFailures() async throws {
    let malformed = HTTPDataTransportStub([try .http(json: #"{"ok":true}"#)])
    await #expect(throws: SureAPIError.decoding) { try await client(malformed).deleteAccount() }
    let refused = HTTPDataTransportStub([try .http(json: #"{"error":"deactivation_failed"}"#, status: 422)])
    await #expect(throws: SureAPIError.validation) { try await client(refused).deleteAccount() }
    // 401 and 403 carry no body in the contract.
    let unauthorized = HTTPDataTransportStub([try .http(json: "", status: 401)])
    await #expect(throws: SureAPIError.unauthorized) { try await client(unauthorized).deleteAccount() }
    let forbidden = HTTPDataTransportStub([try .http(json: "", status: 403)])
    await #expect(throws: SureAPIError.forbidden) { try await client(forbidden).deleteAccount() }
    let offline = HTTPDataTransportStub([.failure(URLError(.notConnectedToInternet))])
    await #expect(throws: SureAPIError.transport) { try await client(offline).deleteAccount() }
  }

  @Test("Without backend access nothing is sent")
  @MainActor
  func gateStopsEveryCall() async throws {
    let stub = HTTPDataTransportStub([])
    let gated = GatedAccountManagementClient(
      base: client(stub), gate: BackendAccessGate(),
      serverURL: { URL(string: "https://sure.example") }
    )
    await #expect(throws: BackendAccessError.self) { _ = try await gated.enableAI() }
    await #expect(throws: BackendAccessError.self) { try await gated.startReset() }
    await #expect(throws: BackendAccessError.self) { _ = try await gated.resetStatus() }
    await #expect(throws: BackendAccessError.self) { try await gated.deleteAccount() }
    #expect(await stub.requests().isEmpty)
  }

  @Test("Signed out, nothing is sent; with access, the call goes through")
  @MainActor
  func gateNeedsASession() async throws {
    let stub = HTTPDataTransportStub([try .http(json: #"{"message":"Account has been deleted"}"#)])
    var server: URL?
    let gated = GatedAccountManagementClient(base: client(stub), gate: entitledTestGate(), serverURL: { server })
    await #expect(throws: DataFailure.authentication) { try await gated.deleteAccount() }
    #expect(await stub.requests().isEmpty)
    server = URL(string: "https://sure.example")
    try await gated.deleteAccount()
    #expect(await stub.requests().count == 1)
  }

  private func client(_ stub: HTTPDataTransportStub) -> UserAccountAPIClient {
    UserAccountAPIClient(transport: SureAPITransport(
      baseURL: URL(string: "https://sure.example")!, dataTransport: stub,
      authorizer: UnauthenticatedRequestAuthorizer()
    ))
  }
}
