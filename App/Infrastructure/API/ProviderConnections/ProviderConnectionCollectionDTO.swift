import Foundation

/// `GET /api/v1/provider_connections`. Not paginated: Sure returns every
/// connection in the family in one response.
struct ProviderConnectionCollectionDTO: Decodable {
  var data: [ProviderConnectionDTO]
}

struct ProviderConnectionDTO: Decodable {
  var id: UUID
  var provider: String
  var name: String
  var status: String?
  var requiresUpdate: Bool?
  var scheduledForDeletion: Bool?
  var pendingAccountSetup: Bool?
  var institution: InstitutionDTO
  var accounts: AccountsDTO
  var sync: SyncDTO

  struct InstitutionDTO: Decodable {
    var name: String?
  }

  struct AccountsDTO: Decodable {
    var totalCount: Int
    var linkedCount: Int
    /// Required upstream once added (we-promise/sure#6209); optional here so
    /// a server from before it still decodes, and its accounts show no time.
    var linkedAccountIDs: [UUID]?

    enum CodingKeys: String, CodingKey {
      case totalCount = "total_count"
      case linkedCount = "linked_count"
      case linkedAccountIDs = "linked_account_ids"
    }
  }

  struct SyncDTO: Decodable {
    var syncing: Bool
    var lastSyncedAt: Date?
    var latest: LatestDTO?

    enum CodingKeys: String, CodingKey {
      case syncing, latest
      case lastSyncedAt = "last_synced_at"
    }
  }

  struct LatestDTO: Decodable {
    var status: String
  }

  enum CodingKeys: String, CodingKey {
    case id, provider, name, status, institution, accounts, sync
    case requiresUpdate = "requires_update"
    case scheduledForDeletion = "scheduled_for_deletion"
    case pendingAccountSetup = "pending_account_setup"
  }
}
