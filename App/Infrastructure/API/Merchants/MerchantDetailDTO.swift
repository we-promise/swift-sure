import Foundation

/// One merchant from `GET /api/v1/merchants`, a bare array of these.
struct MerchantDetailDTO: Decodable {
  var id: UUID
  var name: String
  /// `FamilyMerchant` or `ProviderMerchant`.
  var type: String
  var logoURL: String?

  enum CodingKeys: String, CodingKey {
    case id, name, type
    case logoURL = "logo_url"
  }
}
