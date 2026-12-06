import Foundation

/// `GET /api/v1/family_settings`.
struct FamilySettingsDTO: Decodable {
  var id: UUID
  var name: String?
  var currency: String
  var locale: String
  var dateFormat: String
  var country: String?
  var timezone: String?
  var monthStartDay: Int
  var moniker: String
  var defaultAccountSharing: String
  var customEnabledCurrencies: Bool
  var enabledCurrencies: [String]
  var createdAt: Date
  var updatedAt: Date

  enum CodingKeys: String, CodingKey {
    case id, name, currency, locale, country, timezone, moniker
    case dateFormat = "date_format"
    case monthStartDay = "month_start_day"
    case defaultAccountSharing = "default_account_sharing"
    case customEnabledCurrencies = "custom_enabled_currencies"
    case enabledCurrencies = "enabled_currencies"
    case createdAt = "created_at"
    case updatedAt = "updated_at"
  }
}
