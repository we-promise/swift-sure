import Foundation

struct ProviderConnectionsAPIClient {
  var transport: SureAPITransport

  /// Connections that are still in use. One scheduled for deletion is left out.
  func fetchAll() async throws -> [BankConnection] {
    let response = try await transport.send(APIRequest<ProviderConnectionCollectionDTO>(
      method: .get,
      pathComponents: ["api", "v1", "provider_connections"]
    ))
    guard Set(response.data.map(\.id)).count == response.data.count else { throw SureAPIError.decoding }
    return try response.data
      .filter { $0.scheduledForDeletion != true }
      .map(Self.map)
  }

  static func map(_ dto: ProviderConnectionDTO) throws -> BankConnection {
    guard dto.accounts.linkedCount >= 0, dto.accounts.totalCount >= 0 else { throw SureAPIError.decoding }
    let accountIDs = dto.accounts.linkedAccountIDs.map(Set.init)
    // Sure documents the list as unique; a repeat means the payload is not
    // what the contract says.
    if let ids = dto.accounts.linkedAccountIDs, ids.count != accountIDs?.count { throw SureAPIError.decoding }
    let institution = dto.institution.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return BankConnection(
      id: dto.id,
      name: institution.isEmpty ? dto.name : institution,
      linkedAccountCount: dto.accounts.linkedCount,
      lastSyncedAt: dto.sync.lastSyncedAt,
      health: health(dto),
      accountIDs: accountIDs,
      isPendingAccountSetup: dto.pendingAccountSetup == true
    )
  }

  /// Signing in again comes first: until then every sync fails.
  private static func health(_ dto: ProviderConnectionDTO) -> BankConnection.Health {
    if dto.requiresUpdate == true { return .needsReconnect }
    if dto.sync.syncing { return .syncing }
    // Sync statuses: pending, syncing, completed, failed, stale.
    switch dto.sync.latest?.status {
    case "failed", "stale": return .failed
    default: return .ok
    }
  }
}
