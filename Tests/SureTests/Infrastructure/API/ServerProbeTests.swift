import Foundation
import SureKit
import Testing
@testable import Sure

struct ServerProbeTests {
  @Test func listsTheProvidersTheServerNames() async throws {
    let stub = HTTPDataTransportStub([try .http(json: """
      {"providers":[{"name":"authentik","strategy":"openid_connect","label":"Sign in with Authentik"},
                    {"name":"google_oauth2","strategy":"google_oauth2","label":"Sign in with Google"}]}
      """)])
    let providers = await ServerProbe(dataTransport: stub).providers(at: " https://sure.example ")
    #expect(providers?.map(\.rawValue) == ["authentik", "google_oauth2"])
    #expect(providers?.first?.label == "Sign in with Authentik")
    #expect(providers?.last?.isGoogle == true)
  }

  @Test func anOlderServerThatCannotListThemStillAnswers() async throws {
    let stub = HTTPDataTransportStub([try .http(json: "", status: 404)])
    #expect(await ServerProbe(dataTransport: stub).providers(at: "https://sure.example") == [])
  }

  @Test func aServerErrorEverywhereIsNoAnswer() async throws {
    let stub = HTTPDataTransportStub([try .http(status: 502), try .http(status: 502)])
    #expect(await ServerProbe(dataTransport: stub).providers(at: "https://sure.example") == nil)
  }

  @Test func nothingReachableIsNoAnswer() async {
    let stub = HTTPDataTransportStub([.failure(URLError(.cannotFindHost)), .failure(URLError(.cannotFindHost))])
    #expect(await ServerProbe(dataTransport: stub).providers(at: "https://sure.example") == nil)
  }

  @Test func anAddressThatIsNotOneIsNoAnswer() async {
    #expect(await ServerProbe(dataTransport: HTTPDataTransportStub([])).providers(at: "not a url") == nil)
    let check = await ServerProbe(dataTransport: HTTPDataTransportStub([])).check("not a url")
    #expect(check.report.failure == .invalidAddress)
    #expect(check.report.attempts == 0)
  }

  /// A new Tailscale name waits for its certificate on the first request,
  /// which outlasts a short timeout; the second try is answered at once.
  @Test func aTimeoutIsTriedOnceMoreAndCanThenSucceed() async throws {
    let stub = HTTPDataTransportStub([.failure(URLError(.timedOut)), try .http(json: #"{"providers":[]}"#)])
    let check = await ServerProbe(dataTransport: stub).check("https://sure.tail0000.ts.net")
    #expect(check.providers == [])
    #expect(check.report.failure == nil)
    #expect(check.report.attempts == 2)
    #expect(check.report.httpStatus == 200)
    #expect(check.report.address == ServerAddressShape(host: .tailscale, hasPort: false, hasPath: false))
    #expect(await stub.requests().allSatisfy { $0.timeoutInterval == 30 })
  }

  @Test func twoTimeoutsSayItTimedOut() async {
    let stub = HTTPDataTransportStub([.failure(URLError(.timedOut)), .failure(URLError(.timedOut))])
    let check = await ServerProbe(dataTransport: stub).check("https://sure.example")
    #expect(check.providers == nil)
    #expect(check.report.failure == .timedOut)
    #expect(check.report.attempts == 2)
    #expect(await stub.requests().count == 2)
  }

  @Test func aNameThatDoesNotResolveIsNotTriedAgain() async {
    let stub = HTTPDataTransportStub([.failure(URLError(.cannotFindHost))])
    let check = await ServerProbe(dataTransport: stub).check("https://sure.example")
    #expect(check.report.failure == .hostNotFound)
    #expect(check.report.attempts == 1)
    #expect(await stub.requests().count == 1)
  }

  @Test func aServerErrorEverywhereKeepsItsStatus() async throws {
    let stub = HTTPDataTransportStub([try .http(status: 502), try .http(status: 503)])
    let check = await ServerProbe(dataTransport: stub).check("https://sure.example:8443/sure")
    #expect(check.report.failure == .serverError)
    #expect(check.report.httpStatus == 503)
    #expect(check.report.address == ServerAddressShape(host: .domain, hasPort: true, hasPath: true))
  }

  /// A proxy can loop on the listing alone while sign-in still works.
  @Test func aRedirectLoopOnTheListingLeavesItToTheHomePage() async throws {
    let stub = HTTPDataTransportStub([.failure(URLError(.httpTooManyRedirects)), try .http(status: 200)])
    let check = await ServerProbe(dataTransport: stub).check("https://sure.example")
    #expect(check.providers == [])
    #expect(check.report.failure == nil)
    #expect(await stub.requests().count == 2)
  }

  @Test func aLostHomePageKeepsTheListingsStatus() async throws {
    let stub = HTTPDataTransportStub([try .http(status: 502), .failure(URLError(.networkConnectionLost)),
      .failure(URLError(.networkConnectionLost))])
    let check = await ServerProbe(dataTransport: stub).check("https://sure.example")
    #expect(check.report.failure == .cannotConnect)
    #expect(check.report.attempts == 2)
    #expect(check.report.httpStatus == 502)
  }

  @Test func transportErrorsHaveFixedCategories() {
    let cases: [(any Error, ServerCheckFailure)] = [
      (URLError(.notConnectedToInternet), .offline),
      (URLError(.cannotFindHost), .hostNotFound),
      (URLError(.dnsLookupFailed), .hostNotFound),
      (URLError(.cannotConnectToHost), .cannotConnect),
      (URLError(.timedOut), .timedOut),
      (URLError(.serverCertificateUntrusted), .certificate),
      (URLError(.secureConnectionFailed), .certificate),
      (URLError(.cancelled), .cancelled),
      (CancellationError(), .cancelled),
      (BackendAccessError.subscriptionRequired, .subscription),
      (URLError(.badURL), .unknown)
    ]
    for (error, failure) in cases { #expect(ServerProbe.failure(error) == failure) }
  }

  @Test func addressShapesNeverKeepTheName() {
    #expect(ServerAddressShape(URL(string: "https://100.78.10.8")!).host == .ipAddress)
    #expect(ServerAddressShape(URL(string: "https://[fd7a::1]")!).host == .ipAddress)
    #expect(ServerAddressShape(URL(string: "https://sure.local")!).host == .local)
    #expect(ServerAddressShape(URL(string: "https://homelab")!).host == .local)
    #expect(ServerAddressShape(URL(string: "https://sure.example.com")!).host == .domain)
  }
}

/// A forward-auth proxy in front of the whole host (issue #90).
struct ServerProbeGatewayTests {
  private static let listing = URL(string: "https://sure.example/api/v1/auth/sso_providers")!

  @Test func aRedirectToAGatewayLoginIsNotASureServer() async throws {
    let stub = HTTPDataTransportStub([
      try .http(status: 302, headers: ["Location": "https://auth.example.com/?rd=x"], url: Self.listing)
    ])
    let check = await ServerProbe(dataTransport: stub).check("https://sure.example")
    #expect(check.providers == nil)
    #expect(check.report.failure == .signInGateway)
    #expect(check.report.httpStatus == 302)
    #expect(await stub.requests().count == 1)
  }

  @Test func aGatewayLoginPageIsNotASureServer() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: "<html>Sign in</html>", headers: ["Content-Type": "text/html"], url: Self.listing)
    ])
    let check = await ServerProbe(dataTransport: stub).check("https://sure.example")
    #expect(check.providers == nil)
    #expect(check.report.failure == .signInGateway)
  }

  @Test func anAddressThatSendsTheAppElsewhereSaysSo() async throws {
    let stub = HTTPDataTransportStub([
      try .http(status: 301, headers: ["Location": "https://www.sure.example/api/v1/auth/sso_providers"],
                url: Self.listing)
    ])
    let check = await ServerProbe(dataTransport: stub).check("https://sure.example")
    #expect(check.report.failure == .movedAddress)
  }

  @Test func aGatewayFoundAfterAServerErrorIsStillAGateway() async throws {
    let stub = HTTPDataTransportStub([
      try .http(status: 502),
      try .http(status: 302, headers: ["Location": "https://auth.example.com/?rd=x"])
    ])
    let check = await ServerProbe(dataTransport: stub).check("https://sure.example")
    #expect(check.report.failure == .signInGateway)
  }
}
