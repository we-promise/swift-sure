import Foundation

struct HoldingsAPIClient {
  var transport: SureAPITransport

  /// Every holding dated on or after `start`, across every page.
  func fetchAll(accountID: UUID?, from start: LocalDate) async throws -> [Holding] {
    var query = [URLQueryItem(name: "start_date", value: start.iso8601String)]
    if let accountID {
      query.append(URLQueryItem(name: "account_id", value: accountID.uuidString.lowercased()))
    }
    let rows = try await transport.investmentPages(HoldingCollectionDTO.self, path: "holdings", query: query)
    guard Set(rows.map(\.id)).count == rows.count else { throw SureAPIError.decoding }
    return try rows.map(Self.map)
  }

  static func map(_ dto: HoldingDTO) throws -> Holding {
    guard let quantity = PlainDecimal.parse(dto.qty), let currency = CurrencyCode(dto.currency) else {
      throw SureAPIError.decoding
    }
    let averageCost = dto.avgCost?.trimmingCharacters(in: .whitespacesAndNewlines)
    return Holding(
      id: dto.id, date: dto.date, quantity: quantity, price: dto.price, amount: dto.amount,
      currency: currency, averageCost: averageCost?.isEmpty == false ? averageCost : nil,
      accountID: dto.account.id, accountName: dto.account.name,
      securityID: dto.security.id, ticker: dto.security.ticker, securityName: dto.security.name
    )
  }
}
