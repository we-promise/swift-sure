import Foundation

struct BalancesAPIClient {
  var transport: SureAPITransport

  /// One account's daily balances between two dates, oldest first.
  func fetchAll(_ request: AccountBalanceRequest) async throws -> [AccountBalancePoint] {
    guard request.startDate <= request.endDate else { throw SureAPIError.validation }
    var page = 1
    var first: PaginationDTO?
    var points: [AccountBalancePoint] = []
    while true {
      try Task.checkCancellation()
      let response = try await transport.send(APIRequest<BalanceCollectionDTO>(
        method: .get,
        pathComponents: ["api", "v1", "balances"],
        queryItems: [
          URLQueryItem(name: "page", value: String(page)),
          URLQueryItem(name: "per_page", value: "100"),
          URLQueryItem(name: "account_id", value: request.accountID.uuidString.lowercased()),
          URLQueryItem(name: "currency", value: request.currency.rawValue),
          URLQueryItem(name: "start_date", value: request.startDate.iso8601String),
          URLQueryItem(name: "end_date", value: request.endDate.iso8601String)
        ]
      ))
      try response.pagination.validate(requestedPage: page, itemCount: response.balances.count, first: first)
      first = first ?? response.pagination
      points += try response.balances.map { try Self.map($0, request: request) }
      guard page < response.pagination.totalPages else {
        guard points.count == response.pagination.totalCount,
              Set(points.map(\.id)).count == points.count else { throw SureAPIError.decoding }
        return points.sorted { $0.date < $1.date }
      }
      page += 1
    }
  }

  /// A record outside what was asked for is a wrong answer, not extra data:
  /// another account's balance or another currency must never join the line.
  private static func map(_ dto: BalanceDTO, request: AccountBalanceRequest) throws -> AccountBalancePoint {
    guard dto.account.id == request.accountID,
          CurrencyCode(dto.currency) == request.currency, dto.balanceCents != Int64.min,
          dto.date >= request.startDate, dto.date <= request.endDate else {
      throw SureAPIError.decoding
    }
    return AccountBalancePoint(
      id: dto.id, date: dto.date, balance: Money(minorUnits: dto.balanceCents, currency: request.currency)
    )
  }
}
