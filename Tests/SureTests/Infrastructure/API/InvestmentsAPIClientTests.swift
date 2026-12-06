import Foundation
import Testing
@testable import Sure

/// Contract: the holdings, trades, securities and security price operations
/// of the Sure OpenAPI document recorded in `Docs/SureContractBaseline.md`
/// under "Investments". Fixtures are sanitized and inline.
@Suite("Holdings, trades, securities and prices API")
struct InvestmentsAPIClientTests {
  private let accountID = UUID(uuidString: "00000000-0000-4000-8000-000000000101")!
  private let securityID = UUID(uuidString: "00000000-0000-4000-8000-000000000601")!
  private let tradeID = UUID(uuidString: "00000000-0000-4000-8000-000000000701")!
  private var start: LocalDate { get throws { try LocalDate(year: 2026, month: 7, day: 15) } }

  private var accountJSON: String {
    #"{"id":"\#(accountID.uuidString.lowercased())","name":"Brokerage","account_type":"investment"}"#
  }

  private func holdingJSON(_ number: Int, qty: String = "10.5") -> String {
    """
    {"id":"00000000-0000-4000-8000-00000000080\(number)","date":"2026-08-14","qty":"\(qty)","price":"$190.12",
     "amount":"$1,996.26","currency":"USD","cost_basis_source":null,"avg_cost":"$150.00","account":\(accountJSON),
     "security":{"id":"\(securityID.uuidString.lowercased())","ticker":"ACME","name":"Acme Corp"},
     "created_at":"2026-08-14T10:00:00Z","updated_at":"2026-08-14T10:00:00Z"}
    """
  }

  private func tradeJSON(qty: String = "-4.0", label: String = "null", security: Bool = true) -> String {
    let securityJSON = security
      ? #"{"id":"\#(securityID.uuidString.lowercased())","ticker":"ACME","name":"Acme Corp"}"#
      : "null"
    return """
    {"id":"\(tradeID.uuidString.lowercased())","date":"2026-08-10","amount":"-$760.48","currency":"USD",
     "name":"Sell 4 shares of ACME","notes":" Rebalance ","qty":"\(qty)","price":"$190.12",
     "investment_activity_label":\(label),"account":\(accountJSON),"security":\(securityJSON),
     "category":{"id":"00000000-0000-4000-8000-000000000201","name":"Investing"},
     "created_at":"2026-08-10T10:00:00Z","updated_at":"2026-08-10T10:00:00Z"}
    """
  }

  private func securityJSON(kind: String = "standard") -> String {
    """
    {"id":"\(securityID.uuidString.lowercased())","ticker":"ACME","name":"Acme Corp","kind":"\(kind)",
     "country_code":"US","exchange_mic":"XNGS","exchange_acronym":"NASDAQ","exchange_operating_mic":"XNAS",
     "exchange_name":"Nasdaq","offline":false,"offline_reason":null,"website_url":"https://acme.example",
     "logo_url":null,"first_provider_price_on":"2020-01-02",
     "created_at":"2026-08-10T10:00:00Z","updated_at":"2026-08-10T10:00:00Z"}
    """
  }

  private func priceJSON(_ number: Int, day: Int, amount: String = "190.12", security: UUID? = nil) -> String {
    """
    {"id":"00000000-0000-4000-8000-00000000090\(number)","date":"2026-08-\(String(format: "%02d", day))",
     "price":"$190.12","price_amount":"\(amount)","currency":"USD","provisional":\(number == 2),
     "security":{"id":"\((security ?? securityID).uuidString.lowercased())","ticker":"ACME","name":"Acme Corp",
       "exchange_operating_mic":"XNAS"},
     "created_at":"2026-08-10T10:00:00Z","updated_at":"2026-08-10T10:00:00Z"}
    """
  }

  private func page(_ key: String, _ items: [String], page: Int = 1, perPage: Int = 100, total: Int? = nil, pages: Int = 1) -> String {
    """
    {"\(key)":[\(items.joined(separator: ","))],
     "pagination":{"page":\(page),"per_page":\(perPage),"total_count":\(total ?? items.count),"total_pages":\(pages)}}
    """
  }

  // MARK: Holdings

  @Test("Holdings are read across every page, from a date and for one account")
  func holdings() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: page("holdings", [holdingJSON(1)], page: 1, perPage: 1, total: 2, pages: 2)),
      try .http(json: page("holdings", [holdingJSON(2, qty: "0.25e1")], page: 2, perPage: 1, total: 2, pages: 2))
    ])
    let holdings = try await HoldingsAPIClient(transport: transport(stub)).fetchAll(accountID: accountID, from: try start)

    #expect(holdings.count == 2)
    #expect(holdings[0].quantity == Decimal(string: "10.5"))
    #expect(holdings[1].quantity == Decimal(string: "2.5"))
    #expect(holdings[0].price == "$190.12")
    #expect(holdings[0].amount == "$1,996.26")
    #expect(holdings[0].averageCost == "$150.00")
    #expect(holdings[0].currency.rawValue == "USD")
    #expect(holdings[0].accountID == accountID)
    #expect(holdings[0].accountName == "Brokerage")
    #expect(holdings[0].securityID == securityID)
    #expect(holdings[0].ticker == "ACME")
    #expect(holdings[0].date.iso8601String == "2026-08-14")

    let requests = await stub.requests()
    #expect(requests.count == 2)
    #expect(requests[0].httpMethod == "GET")
    #expect(requests[0].url?.path == "/api/v1/holdings")
    #expect(query(requests[0]) == [
      "page": "1", "per_page": "100", "start_date": "2026-07-15",
      "account_id": accountID.uuidString.lowercased()
    ])
    #expect(query(requests[1])["page"] == "2")
  }

  @Test("Holdings for every account send no account filter, and none is an empty list")
  func holdingsEmpty() async throws {
    let stub = HTTPDataTransportStub([try .http(json: page("holdings", []))])
    let holdings = try await HoldingsAPIClient(transport: transport(stub)).fetchAll(accountID: nil, from: try start)
    #expect(holdings.isEmpty)
    #expect(query(try #require(await stub.requests().first))["account_id"] == nil)
  }

  @Test("A quantity that is not a number, a missing field and a refusal are all failures")
  func holdingsFailures() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: page("holdings", [holdingJSON(1, qty: "ten")])),
      try .http(json: #"{"holdings":[{"id":"00000000-0000-4000-8000-000000000801"}],"pagination":{"page":1,"per_page":100,"total_count":1,"total_pages":1}}"#),
      try .http(json: #"{"error":"unauthorized"}"#, status: 401),
      try .http(json: #"{"error":"invalid date"}"#, status: 422)
    ])
    let client = HoldingsAPIClient(transport: transport(stub))
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetchAll(accountID: nil, from: try start) }
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetchAll(accountID: nil, from: try start) }
    await #expect(throws: SureAPIError.unauthorized) { _ = try await client.fetchAll(accountID: nil, from: try start) }
    await #expect(throws: SureAPIError.validation) { _ = try await client.fetchAll(accountID: nil, from: try start) }
  }

  // MARK: Trades

  @Test("Trades map shares, Sure's wording of money and the security, newest first")
  func trades() async throws {
    let stub = HTTPDataTransportStub([try .http(json: page("trades", [tradeJSON()]))])
    let trades = try await TradesAPIClient(transport: transport(stub)).fetchAll(accountID: accountID, from: try start)

    let trade = try #require(trades.first)
    #expect(trade.id == tradeID)
    #expect(trade.quantity == -4)
    #expect(trade.side == .sell)
    #expect(trade.price == "$190.12")
    #expect(trade.priceValue == nil)
    #expect(trade.amount == "-$760.48")
    #expect(trade.notes == "Rebalance")
    #expect(trade.security == Trade.SecurityReference(id: securityID, ticker: "ACME", name: "Acme Corp"))
    #expect(trade.categoryName == "Investing")
    #expect(trade.accountID == accountID)

    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "GET")
    #expect(request.url?.path == "/api/v1/trades")
    #expect(query(request) == [
      "page": "1", "per_page": "100", "start_date": "2026-07-15",
      "account_id": accountID.uuidString.lowercased()
    ])
  }

  @Test("A trade without a security keeps none, and Sure's label decides buy or sell")
  func tradeWithoutSecurity() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: page("trades", [tradeJSON(qty: "3", label: #""Sell""#, security: false)]))
    ])
    let trade = try #require(try await TradesAPIClient(transport: transport(stub)).fetchAll(accountID: nil, from: try start).first)
    #expect(trade.security == nil)
    #expect(trade.side == .sell)
    #expect(trade.activityLabel == "Sell")
  }

  @Test("A trade list that is malformed or refused is a failure")
  func tradesFailures() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: page("trades", [tradeJSON(qty: "4 shares")])),
      try .http(json: page("trades", [], total: 3)),
      try .http(json: #"{"error":"unauthorized"}"#, status: 401)
    ])
    let client = TradesAPIClient(transport: transport(stub))
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetchAll(accountID: nil, from: try start) }
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetchAll(accountID: nil, from: try start) }
    await #expect(throws: SureAPIError.unauthorized) { _ = try await client.fetchAll(accountID: nil, from: try start) }
  }

  private func draft(_ security: TradeDraft.SecurityChoice) throws -> TradeDraft {
    TradeDraft(
      accountID: accountID, date: try LocalDate(year: 2026, month: 8, day: 10), side: .buy,
      quantity: try #require(Decimal(string: "2.5")), price: try #require(Decimal(string: "190.5")),
      security: security
    )
  }

  private var createdJSON: String {
    """
    {"id":"\(tradeID.uuidString.lowercased())","date":"2026-08-10","amount":"$475.30","currency":"USD",
     "name":"Buy 2.5 shares of ACME","entryable_type":"Trade","account":\(accountJSON)}
    """
  }

  @Test("A new trade posts the account, date, kind, shares, price and a known security")
  func createTrade() async throws {
    let stub = HTTPDataTransportStub([try .http(json: createdJSON, status: 201)])
    try await TradesAPIClient(transport: transport(stub)).create(try draft(.known(securityID)))

    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "POST")
    #expect(request.url?.path == "/api/v1/trades")
    let fields = try body(request)
    #expect(fields.keys.sorted() == ["account_id", "date", "price", "qty", "security_id", "type"])
    #expect(fields["account_id"] as? String == accountID.uuidString.lowercased())
    #expect(fields["date"] as? String == "2026-08-10")
    #expect(fields["type"] as? String == "buy")
    #expect((fields["qty"] as? NSNumber)?.decimalValue == Decimal(string: "2.5"))
    #expect((fields["price"] as? NSNumber)?.decimalValue == Decimal(string: "190.5"))
    #expect(fields["security_id"] as? String == securityID.uuidString.lowercased())
  }

  @Test("A typed ticker is sent as the ticker, without a security identifier")
  func createTradeWithTicker() async throws {
    let stub = HTTPDataTransportStub([try .http(json: createdJSON, status: 201)])
    try await TradesAPIClient(transport: transport(stub)).create(try draft(.ticker("ACME")))

    let fields = try body(try #require(await stub.requests().first))
    #expect(fields["ticker"] as? String == "ACME")
    #expect(fields["security_id"] == nil)
  }

  @Test("A refused, invalid, unanswerable or malformed create is a failure")
  func createTradeFailures() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: #"{"error":"insufficient_scope"}"#, status: 403),
      try .http(json: #"{"error":"validation_failed","errors":["Qty must be greater than 0"]}"#, status: 422),
      try .http(json: #"{"error":"not_found"}"#, status: 404),
      try .http(json: #"{"date":"2026-08-10"}"#, status: 201)
    ])
    let client = TradesAPIClient(transport: transport(stub))
    await #expect(throws: SureAPIError.forbidden) { try await client.create(try draft(.ticker("ACME"))) }
    await #expect(throws: SureAPIError.validation) { try await client.create(try draft(.ticker("ACME"))) }
    await #expect(throws: SureAPIError.notFound) { try await client.create(try draft(.ticker("ACME"))) }
    await #expect(throws: SureAPIError.decoding) { try await client.create(try draft(.ticker("ACME"))) }
  }

  @Test("An edit patches the date and notes, and the terms only when they changed")
  func updateTrade() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: tradeJSON(qty: "-3")), try .http(json: tradeJSON())
    ])
    let client = TradesAPIClient(transport: transport(stub))
    let day = try LocalDate(year: 2026, month: 8, day: 11)
    let saved = try await client.update(id: tradeID, TradeChange(
      date: day, notes: "Trim", terms: .init(side: .sell, quantity: 3, price: try #require(Decimal(string: "191.5")))
    ))
    _ = try await client.update(id: tradeID, TradeChange(date: day, notes: "", terms: nil))

    #expect(saved.quantity == -3)
    let requests = await stub.requests()
    #expect(requests[0].httpMethod == "PATCH")
    #expect(requests[0].url?.path == "/api/v1/trades/\(tradeID.uuidString.lowercased())")
    let fields = try body(requests[0])
    #expect(fields.keys.sorted() == ["date", "notes", "price", "qty", "type"])
    #expect(fields["date"] as? String == "2026-08-11")
    #expect(fields["notes"] as? String == "Trim")
    #expect(fields["type"] as? String == "sell")
    #expect((fields["qty"] as? NSNumber)?.decimalValue == 3)
    #expect((fields["price"] as? NSNumber)?.decimalValue == Decimal(string: "191.5"))
    #expect(try body(requests[1]).keys.sorted() == ["date", "notes"])
  }

  @Test("An edit that is refused, missing or answered with nonsense is a failure")
  func updateTradeFailures() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: #"{"error":"insufficient_scope"}"#, status: 403),
      try .http(json: #"{"error":"not_found"}"#, status: 404),
      try .http(json: #"{"id":"nope"}"#)
    ])
    let client = TradesAPIClient(transport: transport(stub))
    let change = TradeChange(date: try start, notes: "", terms: nil)
    await #expect(throws: SureAPIError.forbidden) { _ = try await client.update(id: tradeID, change) }
    await #expect(throws: SureAPIError.notFound) { _ = try await client.update(id: tradeID, change) }
    await #expect(throws: SureAPIError.decoding) { _ = try await client.update(id: tradeID, change) }
  }

  @Test("Deleting sends DELETE and reports a missing trade or a read-only key")
  func deleteTrade() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: #"{"message":"Trade deleted successfully"}"#),
      try .http(json: #"{"error":"not_found"}"#, status: 404),
      try .http(json: #"{"error":"insufficient_scope"}"#, status: 403)
    ])
    let client = TradesAPIClient(transport: transport(stub))
    try await client.delete(id: tradeID)
    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "DELETE")
    #expect(request.url?.path == "/api/v1/trades/\(tradeID.uuidString.lowercased())")
    await #expect(throws: SureAPIError.notFound) { try await client.delete(id: tradeID) }
    await #expect(throws: SureAPIError.forbidden) { try await client.delete(id: tradeID) }
  }

  // MARK: Securities

  @Test("Securities are read across every page and map their facts")
  func securities() async throws {
    let stub = HTTPDataTransportStub([try .http(json: page("securities", [securityJSON()]))])
    let security = try #require(try await SecuritiesAPIClient(transport: transport(stub)).fetchAll().first)

    #expect(security.id == securityID)
    #expect(security.ticker == "ACME")
    #expect(security.kind == .standard)
    #expect(security.exchange == "Nasdaq")
    #expect(security.countryCode == "US")
    #expect(security.websiteURL?.host() == "acme.example")
    #expect(security.firstPriceOn?.iso8601String == "2020-01-02")
    #expect(!security.isOffline)
    let request = try #require(await stub.requests().first)
    #expect(request.url?.path == "/api/v1/securities")
    #expect(query(request) == ["page": "1", "per_page": "100"])
  }

  @Test("One security is read by its identifier")
  func security() async throws {
    let stub = HTTPDataTransportStub([try .http(json: securityJSON(kind: "cash"))])
    let security = try await SecuritiesAPIClient(transport: transport(stub)).fetch(id: securityID)
    #expect(security.kind == .cash)
    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "GET")
    #expect(request.url?.path == "/api/v1/securities/\(securityID.uuidString.lowercased())")
  }

  @Test("An unknown kind is not guessed at, and a refusal or a missing security is a failure")
  func securityFailures() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: securityJSON(kind: "mystery")),
      try .http(json: #"{"error":"insufficient_scope"}"#, status: 403),
      try .http(json: #"{"error":"not_found"}"#, status: 404),
      try .http(json: page("securities", [securityJSON(kind: "mystery")])),
      try .http(json: #"{"error":"invalid filter"}"#, status: 422)
    ])
    let client = SecuritiesAPIClient(transport: transport(stub))
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetch(id: securityID) }
    await #expect(throws: SureAPIError.forbidden) { _ = try await client.fetch(id: securityID) }
    await #expect(throws: SureAPIError.notFound) { _ = try await client.fetch(id: securityID) }
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetchAll() }
    await #expect(throws: SureAPIError.validation) { _ = try await client.fetchAll() }
  }

  // MARK: Prices

  @Test("Prices are read for one security from a date, oldest first, with the exact amount")
  func prices() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: page("security_prices", [priceJSON(2, day: 12, amount: "191.5"), priceJSON(1, day: 11)]))
    ])
    let prices = try await SecurityPricesAPIClient(transport: transport(stub)).fetchAll(securityID: securityID, from: try start)

    #expect(prices.map(\.date.iso8601String) == ["2026-08-11", "2026-08-12"])
    #expect(prices[0].amount == Decimal(string: "190.12"))
    #expect(prices[1].amount == Decimal(string: "191.5"))
    #expect(prices[0].price == "$190.12")
    #expect(prices[0].currency.rawValue == "USD")
    #expect(prices.map(\.isProvisional) == [false, true])
    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "GET")
    #expect(request.url?.path == "/api/v1/security_prices")
    #expect(query(request) == [
      "page": "1", "per_page": "100", "start_date": "2026-07-15",
      "security_id": securityID.uuidString.lowercased()
    ])
  }

  @Test("A price that is not a number, or belongs to another security, or is refused, is a failure")
  func pricesFailures() async throws {
    let other = UUID(uuidString: "00000000-0000-4000-8000-000000000699")!
    let stub = HTTPDataTransportStub([
      try .http(json: page("security_prices", [priceJSON(1, day: 11, amount: "$190.12")])),
      try .http(json: page("security_prices", [priceJSON(1, day: 11, security: other)])),
      try .http(json: #"{"error":"insufficient_scope"}"#, status: 403)
    ])
    let client = SecurityPricesAPIClient(transport: transport(stub))
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetchAll(securityID: securityID, from: try start) }
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetchAll(securityID: securityID, from: try start) }
    await #expect(throws: SureAPIError.forbidden) { _ = try await client.fetchAll(securityID: securityID, from: try start) }
  }

  // MARK: Support

  private func transport(_ stub: HTTPDataTransportStub) -> SureAPITransport {
    SureAPITransport(
      baseURL: URL(string: "https://sure.example")!, dataTransport: stub,
      authorizer: UnauthenticatedRequestAuthorizer()
    )
  }

  private func query(_ request: URLRequest) -> [String: String] {
    let items = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems ?? []
    return Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
  }

  private func body(_ request: URLRequest) throws -> [String: Any] {
    let object = try JSONSerialization.jsonObject(with: try #require(request.httpBody)) as? [String: Any]
    return try #require(object?["trade"] as? [String: Any])
  }
}
