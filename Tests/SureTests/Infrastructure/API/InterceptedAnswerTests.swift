import Foundation
import Testing
@testable import Sure
import SureKit

/// Answers from a forward-auth proxy in front of Sure (issue #90). The
/// shapes follow what nginx with Authelia, Traefik ForwardAuth, Authentik's
/// embedded outpost and oauth2-proxy send a client without their cookie.
@Suite("Answers from in front of Sure")
struct InterceptedAnswerTests {
  private static let request = URL(string: "https://sure.example/api/v1/auth/login")!

  private static func response(
    _ status: Int, location: String? = nil, type: String? = nil
  ) -> HTTPURLResponse {
    var headers: [String: String] = [:]
    headers["Location"] = location
    headers["Content-Type"] = type
    return HTTPURLResponse(url: request, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
  }

  @Test("A redirect to a gateway's login is a sign-in gateway", arguments: [302, 303, 307])
  func redirectToLogin(status: Int) {
    let answer = InterceptedAnswer(
      Self.response(status, location: "https://auth.example.com/?rd=https%3A%2F%2Fsure.example%2Fapi"),
      requestURL: Self.request)
    #expect(answer == .signInGateway)
  }

  @Test("A same-host redirect to a gateway path is a sign-in gateway")
  func sameHostOutpost() {
    let answer = InterceptedAnswer(
      Self.response(302, location: "/outpost.goauthentik.io/start?rd=%2Fapi%2Fv1%2Fauth%2Flogin"),
      requestURL: Self.request)
    #expect(answer == .signInGateway)
  }

  @Test("The same path on another host is a moved address")
  func movedAddress() {
    let answer = InterceptedAnswer(
      Self.response(301, location: "https://www.sure.example/api/v1/auth/login"),
      requestURL: Self.request)
    #expect(answer == .movedAddress)
  }

  @Test("A documented redirect is Sure's own")
  func expectedRedirect() {
    let answer = InterceptedAnswer(
      Self.response(302, location: "https://files.example/export.zip"),
      requestURL: Self.request, isExpectedStatus: true)
    #expect(answer == nil)
  }

  @Test("A login page in place of JSON is a sign-in gateway", arguments: [200, 401, 403])
  func loginPage(status: Int) {
    let answer = InterceptedAnswer(
      Self.response(status, type: "text/html; charset=utf-8"), requestURL: Self.request)
    #expect(answer == .signInGateway)
  }

  @Test("Proxy authentication required is a sign-in gateway")
  func proxyAuthentication() {
    #expect(InterceptedAnswer(Self.response(407), requestURL: Self.request) == .signInGateway)
  }

  @Test("Sure's own answers and a proxy's error pages are not intercepted")
  func sureAnswers() {
    #expect(InterceptedAnswer(Self.response(200, type: "application/json"), requestURL: Self.request) == nil)
    #expect(InterceptedAnswer(Self.response(401, type: "application/json"), requestURL: Self.request) == nil)
    #expect(InterceptedAnswer(Self.response(401), requestURL: Self.request) == nil)
    #expect(InterceptedAnswer(Self.response(404, type: "text/html"), requestURL: Self.request) == nil)
    #expect(InterceptedAnswer(Self.response(502, type: "text/html"), requestURL: Self.request) == nil)
    #expect(InterceptedAnswer(Self.response(304), requestURL: Self.request) == nil)
  }

  @Test("Sure traffic follows a redirect only on the origin it asked")
  func redirectPolicy() throws {
    let origin = try #require(URL(string: "https://sure.example/api/v1/accounts"))
    #expect(SureRedirectPolicy.allowsRedirect(from: origin, to: URL(string: "https://sure.example/api/v1/accounts/")))
    #expect(SureRedirectPolicy.allowsRedirect(from: origin, to: URL(string: "https://SURE.example/other")))
    #expect(!SureRedirectPolicy.allowsRedirect(from: origin, to: URL(string: "https://auth.example.com/?rd=x")))
    #expect(!SureRedirectPolicy.allowsRedirect(from: origin, to: URL(string: "https://www.sure.example/api/v1/accounts")))
    #expect(!SureRedirectPolicy.allowsRedirect(from: origin, to: URL(string: "http://sure.example/api/v1/accounts")))
    #expect(!SureRedirectPolicy.allowsRedirect(from: origin, to: URL(string: "https://sure.example:8443/api")))
    #expect(!SureRedirectPolicy.allowsRedirect(from: origin, to: nil))
  }

  @Test("Password sign-in behind a gateway says so")
  func passwordSignIn() async throws {
    let stub = HTTPDataTransportStub([
      try .http(status: 302, headers: ["Location": "https://auth.example.com/?rd=x"],
                url: Self.request)
    ])
    await #expect(throws: MobileSSOError.intercepted(.signInGateway)) {
      try await MobileSSOHTTPClient(dataTransport: stub).login(
        email: "person@example.com", password: "secret",
        device: MobileDeviceInformation(
          deviceID: "device", deviceName: "Phone", deviceType: "ios", osVersion: "26", appVersion: "1"),
        server: OAuthServerURL("https://sure.example"))
    }
  }

  @Test("Passkey registration behind a gateway says so")
  func passkeyRegistration() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: "<html></html>", status: 200, headers: ["Content-Type": "text/html"],
                url: URL(string: "https://sure.example/register")!)
    ])
    let client = OAuthHTTPClient(dataTransport: stub, clientIDStore: NoClientIDStore())
    await #expect(throws: PasskeyOAuthError.intercepted(.signInGateway)) {
      _ = try await client.clientID(
        server: OAuthServerURL("https://sure.example"),
        redirectURL: URL(string: "http://127.0.0.1:53921/oauth/callback")!)
    }
  }

  @Test("Downloaded data still shows behind a gateway or after a move")
  func cachedReads() {
    #expect(DataFailure(SureAPIError.intercepted(.signInGateway)) == .signInGateway)
    #expect(DataFailure(SureAPIError.intercepted(.movedAddress)) == .movedAddress)
    #expect(DataFailure.signInGateway.allowsCachedRead)
    #expect(DataFailure.movedAddress.allowsCachedRead)
    #expect(SignInReport.classify(SureAPIError.intercepted(.signInGateway)).0 == .signInGateway)
    #expect(SignInReport.classify(MobileSSOError.intercepted(.movedAddress)).0 == .movedAddress)
  }
}

private struct NoClientIDStore: OAuthClientIDStoring {
  func clientID(for serverURL: URL) -> String? { nil }
  func setClientID(_ clientID: String, for serverURL: URL) {}
}
