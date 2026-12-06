import Foundation

/// How the family has set Sure up. Read-only here.
struct FamilySettings: Equatable, Sendable {
  var id: UUID
  var name: String?
  var currency: String
  var locale: String
  /// A `strftime` pattern such as `%m-%d-%Y`.
  var dateFormat: String
  var country: String?
  var timezone: String?
  /// The day of the month a budget month starts on, 1 to 28.
  var monthStartDay: Int
  var enabledCurrencies: [String]
}
