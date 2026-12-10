import Foundation
import Testing
@testable import Sure

/// Contract: `GET /api/v1/provider_connections` in the Sure OpenAPI at the
/// revision pinned in `Docs/SureContractBaseline.md`.
@Suite("Provider connections API")
struct ProviderConnectionsAPIClientTests {
  private func id(_ suffix: String) -> UUID { UUID(uuidString: "00000000-0000-4000-8000-00000000\(suffix)")! }

  @Test("Maps each connection's sync time and state, and leaves out one being deleted")
  func success() async throws {
    let stub = HTTPDataTransportStub([try .http(fixture: "provider-connections-success")])
    let connections = try await ProviderConnectionsAPIClient(transport: transport(stub)).fetchAll()

    #expect(connections.map(\.id) == [id("c001"), id("c002"), id("c003")])
    let healthy = try #require(connections.first)
    #expect(healthy.name == "First Harbor Bank")
    #expect(healthy.linkedAccountCount == 3)
    #expect(healthy.lastSyncedAt == Date(timeIntervalSince1970: 1_789_354_800))
    #expect(healthy.health == .ok)
    #expect(healthy.accountIDs == [id("a001"), id("a002")])
    #expect(!healthy.isPendingAccountSetup)
    // A failed sync keeps the last time one finished.
    #expect(connections[1].health == .failed)
    #expect(connections[1].lastSyncedAt == Date(timeIntervalSince1970: 1_789_115_400))
    // Signing in again outranks a sync that is running, and the connection's
    // own name stands in for a missing institution.
    #expect(connections[2].health == .needsReconnect)
    #expect(connections[2].name == "Lunch Flow")
    #expect(connections[2].lastSyncedAt == nil)
    #expect(connections[2].isPendingAccountSetup)
    #expect(connections[2].accountIDs == [])

    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "GET")
    #expect(request.url?.path == "/api/v1/provider_connections")
  }

  @Test("A server from before linked_account_ids still decodes, and names no accounts")
  func withoutAccountIDs() async throws {
    let stub = HTTPDataTransportStub([try .http(fixture: "provider-connections-without-account-ids")])
    let connection = try #require(try await ProviderConnectionsAPIClient(transport: transport(stub)).fetchAll().first)
    #expect(connection.accountIDs == nil)
    #expect(connection.linkedAccountCount == 3)
  }

  @Test("An account ID that is not a UUID fails the read instead of being dropped")
  func malformedAccountIDs() async throws {
    let stub = HTTPDataTransportStub([try .http(fixture: "provider-connections-malformed-account-ids")])
    await #expect(throws: (any Error).self) {
      try await ProviderConnectionsAPIClient(transport: transport(stub)).fetchAll()
    }
  }

  @Test("No connections is an empty list")
  func empty() async throws {
    let stub = HTTPDataTransportStub([try .http(fixture: "provider-connections-empty")])
    #expect(try await ProviderConnectionsAPIClient(transport: transport(stub)).fetchAll().isEmpty)
  }

  @Test("A connection missing required fields fails instead of being dropped")
  func malformed() async throws {
    let stub = HTTPDataTransportStub([try .http(fixture: "provider-connections-malformed")])
    await #expect(throws: (any Error).self) {
      try await ProviderConnectionsAPIClient(transport: transport(stub)).fetchAll()
    }
  }

  @Test("A key without read scope is an authorization failure, not bad credentials")
  func insufficientScope() async throws {
    let stub = HTTPDataTransportStub([try .http(fixture: "error-insufficient-scope", status: 403)])
    do {
      _ = try await ProviderConnectionsAPIClient(transport: transport(stub)).fetchAll()
      Issue.record("Expected a failure")
    } catch {
      #expect(DataFailure(error) == .authorization)
    }
  }

  private func transport(_ stub: HTTPDataTransportStub) -> SureAPITransport {
    SureAPITransport(
      baseURL: URL(string: "https://sure.example")!, dataTransport: stub,
      authorizer: UnauthenticatedRequestAuthorizer()
    )
  }
}
