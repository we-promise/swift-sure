import Foundation

struct SecuritiesAPIClient {
  var transport: SureAPITransport

  /// Every security, across every page, by ticker.
  func fetchAll() async throws -> [InvestmentSecurity] {
    let rows = try await transport.investmentPages(SecurityCollectionDTO.self, path: "securities")
    guard Set(rows.map(\.id)).count == rows.count else { throw SureAPIError.decoding }
    return try rows.map(Self.map).sorted { ($0.ticker, $0.id.uuidString) < ($1.ticker, $1.id.uuidString) }
  }

  func fetch(id: UUID) async throws -> InvestmentSecurity {
    try Self.map(try await transport.send(APIRequest<SecurityDTO>(
      method: .get,
      pathComponents: ["api", "v1", "securities", id.uuidString.lowercased()]
    )))
  }

  static func map(_ dto: SecurityDTO) throws -> InvestmentSecurity {
    guard let kind = InvestmentSecurity.Kind(rawValue: dto.kind) else { throw SureAPIError.decoding }
    let website = dto.websiteURL.flatMap(URL.init(string:)).flatMap { url in
      url.scheme == "https" || url.scheme == "http" ? url : nil
    }
    return InvestmentSecurity(
      id: dto.id, ticker: dto.ticker, name: dto.name, kind: kind, countryCode: dto.countryCode,
      exchangeName: dto.exchangeName, exchangeAcronym: dto.exchangeAcronym, exchangeMIC: dto.exchangeMIC,
      exchangeOperatingMIC: dto.exchangeOperatingMIC, isOffline: dto.offline, offlineReason: dto.offlineReason,
      websiteURL: website, firstPriceOn: dto.firstProviderPriceOn
    )
  }
}
