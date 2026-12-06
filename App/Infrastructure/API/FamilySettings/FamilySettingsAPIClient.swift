import Foundation

/// How the family has set Sure up: currency, date format and the like.
struct FamilySettingsAPIClient {
  var transport: SureAPITransport

  func fetch() async throws -> FamilySettings {
    let dto = try await transport.send(APIRequest<FamilySettingsDTO>(
      method: .get,
      pathComponents: ["api", "v1", "family_settings"]
    ))
    guard !dto.currency.isEmpty, !dto.dateFormat.isEmpty, (1...28).contains(dto.monthStartDay) else {
      throw SureAPIError.decoding
    }
    return FamilySettings(
      id: dto.id, name: dto.name, currency: dto.currency, locale: dto.locale, dateFormat: dto.dateFormat,
      country: dto.country, timezone: dto.timezone, monthStartDay: dto.monthStartDay,
      enabledCurrencies: dto.enabledCurrencies
    )
  }
}
