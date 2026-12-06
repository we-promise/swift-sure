import Foundation

struct SecurityPricesAPIClient {
  var transport: SureAPITransport

  /// One security's prices dated on or after `start`, across every page,
  /// oldest first.
  func fetchAll(securityID: UUID, from start: LocalDate) async throws -> [SecurityPrice] {
    let rows = try await transport.investmentPages(
      SecurityPriceCollectionDTO.self, path: "security_prices",
      query: [
        URLQueryItem(name: "security_id", value: securityID.uuidString.lowercased()),
        URLQueryItem(name: "start_date", value: start.iso8601String)
      ]
    )
    guard Set(rows.map(\.id)).count == rows.count,
          rows.allSatisfy({ $0.security.id == securityID }) else { throw SureAPIError.decoding }
    return try rows.map(Self.map).sorted { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) }
  }

  static func map(_ dto: SecurityPriceDTO) throws -> SecurityPrice {
    guard let amount = PlainDecimal.parse(dto.priceAmount), let currency = CurrencyCode(dto.currency) else {
      throw SureAPIError.decoding
    }
    return SecurityPrice(
      id: dto.id, date: dto.date, price: dto.price, amount: amount,
      currency: currency, isProvisional: dto.provisional
    )
  }
}
