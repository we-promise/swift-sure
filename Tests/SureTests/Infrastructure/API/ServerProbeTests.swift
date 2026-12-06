import Foundation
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
  }
}
