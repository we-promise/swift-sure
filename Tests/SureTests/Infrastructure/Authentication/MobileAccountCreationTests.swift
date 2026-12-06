import Foundation
import Testing
@testable import Sure
import SureKit

/// Contract: `POST /api/v1/auth/signup`, `/api/v1/auth/sso_link` and
/// `/api/v1/auth/sso_create_account` in the Sure OpenAPI at the revision
/// pinned in `Docs/SureContractBaseline.md`. Inline fixtures are made up.
@Suite("Mobile sign-up and SSO onboarding contract")
struct MobileAccountCreationTests {
  private static let tokens = #"{"access_token":"access-1","refresh_token":"refresh-1","token_type":"Bearer","expires_in":2592000,"created_at":1789354800,"user":{"id":"00000000-0000-4000-8000-00000000a001","email":"person@example.com","first_name":"Taylor","last_name":"Lee","ui_layout":"dashboard","ai_enabled":false}}"#
  private static let device = MobileDeviceInformation(
    deviceID: "device-123", deviceName: "Test iPhone", deviceType: "ios", osVersion: "26.2", appVersion: "1.0"
  )

  // MARK: Sign up

  @Test("Sign-up sends the user, the whole device and the invite code")
  func signUp() async throws {
    let stub = HTTPDataTransportStub([try .http(json: Self.tokens, status: 201)])
    let tokens = try await MobileSSOHTTPClient(dataTransport: stub).signUp(
      SignUpDetails(email: "person@example.com", password: "Password1!", firstName: "Taylor",
        lastName: "Lee", inviteCode: "invite-1"),
      device: Self.device, server: OAuthServerURL("https://sure.example/base")
    )
    #expect(tokens.accessToken == "access-1")
    #expect(tokens.refreshToken == "refresh-1")

    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "POST")
    #expect(request.url?.absoluteString == "https://sure.example/base/api/v1/auth/signup")
    #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
    let body = try jsonObject(request)
    #expect(Set(body.keys) == ["user", "device", "invite_code"])
    #expect(body["invite_code"] as? String == "invite-1")
    let user = try #require(body["user"] as? [String: String])
    #expect(user == ["email": "person@example.com", "password": "Password1!",
                     "first_name": "Taylor", "last_name": "Lee"])
    let device = try #require(body["device"] as? [String: String])
    #expect(device == ["device_id": "device-123", "device_name": "Test iPhone", "device_type": "ios",
                       "os_version": "26.2", "app_version": "1.0"])
  }

  @Test("Sign-up leaves out what was not given")
  func signUpOptionalFields() async throws {
    let stub = HTTPDataTransportStub([try .http(json: Self.tokens, status: 201)])
    _ = try await MobileSSOHTTPClient(dataTransport: stub).signUp(
      SignUpDetails(email: "person@example.com", password: "Password1!"),
      device: Self.device, server: OAuthServerURL("https://sure.example")
    )
    let body = try jsonObject(try #require(await stub.requests().first))
    #expect(Set(body.keys) == ["user", "device"])
    #expect(Set(try #require(body["user"] as? [String: String]).keys) == ["email", "password"])
  }

  @Test("A sign-up Sure does not accept carries its reasons, shortened", arguments: [
    (#"{"error":"validation_failed","errors":["Email has already been taken","Password is too short"]}"#,
     ["Email has already been taken", "Password is too short"]),
    (#"{"error":"validation_failed","details":["Email is invalid"]}"#, ["Email is invalid"]),
    (#"{"error":"validation_failed","message":" Password is too weak "}"#, ["Password is too weak"]),
    (#"{"error":"validation_failed","details":{"email":["taken"]}}"#, [String]()),
    (#"{"error":"validation_failed","errors":["a","b","c","d"]}"#, ["a", "b", "c"]),
    ("not json", [String]())
  ])
  func signUpRejected(_ json: String, _ messages: [String]) async throws {
    let stub = HTTPDataTransportStub([try .http(json: json, status: 422)])
    await #expect(throws: MobileSSOError.rejected(messages)) {
      try await MobileSSOHTTPClient(dataTransport: stub).signUp(
        SignUpDetails(email: "person@example.com", password: "Password1!"),
        device: Self.device, server: OAuthServerURL("https://sure.example")
      )
    }
  }

  @Test("Sign-up says when an invite code is needed, and when the server failed")
  func signUpFailures() async throws {
    let client = { (stub: HTTPDataTransportStub) in
      try await MobileSSOHTTPClient(dataTransport: stub).signUp(
        SignUpDetails(email: "person@example.com", password: "Password1!"),
        device: Self.device, server: OAuthServerURL("https://sure.example")
      )
    }
    let invite = HTTPDataTransportStub([try .http(json: #"{"error":"Invite code is required"}"#, status: 403)])
    await #expect(throws: MobileSSOError.inviteCodeRequired) { try await client(invite) }
    let server = HTTPDataTransportStub([try .http(json: "{}", status: 500)])
    await #expect(throws: MobileSSOError.server(500)) { try await client(server) }
    let malformed = HTTPDataTransportStub([try .http(json: #"{"user":{}}"#, status: 201)])
    await #expect(throws: MobileSSOError.invalidCallback) { try await client(malformed) }
    let offline = HTTPDataTransportStub([.failure(URLError(.notConnectedToInternet))])
    await #expect(throws: MobileSSOError.transport) { try await client(offline) }
  }

  @Test("A rejected sign-up reads as sentences, with a fallback when Sure gives no reason")
  func rejectedText() {
    #expect(MobileSSOError.rejected(["Email has already been taken", "Password is too short."]).localizedDescription
      == "Email has already been taken. Password is too short.")
    #expect(MobileSSOError.rejected([]).localizedDescription
      == "Sure didn’t accept those details. Check them and try again.")
  }

  // MARK: Link

  @Test("Linking sends the code, email and password in the body only")
  func link() async throws {
    let stub = HTTPDataTransportStub([try .http(json: Self.tokens)])
    let tokens = try await MobileSSOHTTPClient(dataTransport: stub).linkAccount(
      linkingCode: "link-123", email: "person@example.com", password: "Password1!",
      server: OAuthServerURL("https://sure.example")
    )
    #expect(tokens.accessToken == "access-1")

    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "POST")
    #expect(request.url?.absoluteString == "https://sure.example/api/v1/auth/sso_link")
    #expect(try jsonObject(request) as? [String: String]
      == ["linking_code": "link-123", "email": "person@example.com", "password": "Password1!"])
  }

  @Test("Linking tells its documented failures apart", arguments: [
    (400, #"{"error":"Linking code is required"}"#, MobileSSOError.linkExpired),
    (401, #"{"error":"Invalid email or password"}"#, .linkRejected),
    (401, #"{"error":"Two-factor authentication required","mfa_required":true}"#, .linkNeedsSecondFactor),
    (403, #"{"error":"SSO identity removed"}"#, .linkUnavailable),
    (500, "{}", .server(500))
  ])
  func linkFailures(_ status: Int, _ json: String, _ expected: MobileSSOError) async throws {
    let stub = HTTPDataTransportStub([try .http(json: json, status: status)])
    await #expect(throws: expected) {
      try await MobileSSOHTTPClient(dataTransport: stub).linkAccount(
        linkingCode: "link-123", email: "person@example.com", password: "Password1!",
        server: OAuthServerURL("https://sure.example")
      )
    }
  }

  // MARK: Create

  @Test("A new account from single sign-on sends the code and any names")
  func create() async throws {
    let stub = HTTPDataTransportStub([try .http(json: Self.tokens), try .http(json: Self.tokens)])
    let client = MobileSSOHTTPClient(dataTransport: stub)
    _ = try await client.createAccount(linkingCode: "link-123", firstName: "Taylor", lastName: nil,
      server: OAuthServerURL("https://sure.example"))
    _ = try await client.createAccount(linkingCode: "link-123", firstName: nil, lastName: nil,
      server: OAuthServerURL("https://sure.example"))

    let requests = await stub.requests()
    #expect(requests[0].httpMethod == "POST")
    #expect(requests[0].url?.absoluteString == "https://sure.example/api/v1/auth/sso_create_account")
    #expect(try jsonObject(requests[0]) as? [String: String] == ["linking_code": "link-123", "first_name": "Taylor"])
    #expect(try jsonObject(requests[1]) as? [String: String] == ["linking_code": "link-123"])
  }

  @Test("Creating tells its documented failures apart", arguments: [
    (400, #"{"error":"Linking code is required"}"#, MobileSSOError.linkExpired),
    (401, #"{"error":"Linking code is invalid or expired"}"#, .linkExpired),
    (403, #"{"error":"Account creation is disabled"}"#, .accountCreationUnavailable),
    (422, #"{"errors":["Email has already been taken"]}"#, .rejected(["Email has already been taken"])),
    (500, "{}", .server(500))
  ])
  func createFailures(_ status: Int, _ json: String, _ expected: MobileSSOError) async throws {
    let stub = HTTPDataTransportStub([try .http(json: json, status: status)])
    await #expect(throws: expected) {
      try await MobileSSOHTTPClient(dataTransport: stub).createAccount(
        linkingCode: "link-123", firstName: nil, lastName: nil, server: OAuthServerURL("https://sure.example")
      )
    }
  }

  // MARK: Service

  @Test("Each way in is stopped at the access gate before anything is sent")
  @MainActor
  func gate() async throws {
    let stub = HTTPDataTransportStub([])
    let service = makeService(stub, gate: BackendAccessGate())
    await #expect(throws: BackendAccessError.self) {
      _ = try await service.signUp(SignUpDetails(email: "person@example.com", password: "Password1!"),
        serverURL: "https://sure.example")
    }
    await #expect(throws: BackendAccessError.self) {
      _ = try await service.linkAccount(linkingCode: "link-123", email: "person@example.com",
        password: "Password1!", serverURL: "https://sure.example")
    }
    await #expect(throws: BackendAccessError.self) {
      _ = try await service.createAccount(linkingCode: "link-123", firstName: nil, lastName: nil,
        serverURL: "https://sure.example")
    }
    #expect(await stub.requests().isEmpty)
  }

  @Test("Tokens from each way in refresh with this install's device identifier")
  @MainActor
  func deviceIdentifier() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: Self.tokens, status: 201), try .http(json: Self.tokens), try .http(json: Self.tokens)
    ])
    let service = makeService(stub, gate: entitledTestGate())
    let expected = MobileSSOResult.authenticated(
      PasskeyOAuthTokens(accessToken: "access-1", refreshToken: "refresh-1", tokenType: "Bearer",
        expiresIn: 2_592_000, createdAt: 1_789_354_800),
      deviceID: "00000000-0000-0000-0000-000000000123"
    )
    #expect(try await service.signUp(SignUpDetails(email: "person@example.com", password: "Password1!"),
      serverURL: "https://sure.example") == expected)
    #expect(try await service.linkAccount(linkingCode: "link-123", email: "person@example.com",
      password: "Password1!", serverURL: "https://sure.example") == expected)
    #expect(try await service.createAccount(linkingCode: "link-123", firstName: nil, lastName: nil,
      serverURL: "https://sure.example") == expected)
    let signUpBody = try jsonObject(try #require(await stub.requests().first))
    #expect((signUpBody["device"] as? [String: String])?["device_id"] == "00000000-0000-0000-0000-000000000123")
  }

  @MainActor
  private func makeService(_ stub: HTTPDataTransportStub, gate: BackendAccessGate) -> MobileSSOAuthService {
    MobileSSOAuthService(
      httpClient: MobileSSOHTTPClient(dataTransport: stub),
      deviceInformation: MobileDeviceInformationProvider(
        defaults: UserDefaults(suiteName: "MobileAccountCreationTests.\(UUID().uuidString)")!,
        makeID: { UUID(uuidString: "00000000-0000-0000-0000-000000000123")! }
      ),
      accessGate: gate,
      openURL: { _ in false }
    )
  }

  private func jsonObject(_ request: URLRequest) throws -> [String: Any] {
    let body = try #require(request.httpBody)
    return try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
  }
}
