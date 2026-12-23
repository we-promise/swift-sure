import SwiftUI
import SureKit

/// A USD family with a second account in EUR. The server deliberately returns USD.
struct FixtureTransactionEditor: View {
  private static let accounts: [FinanceAccount] = {
    var accounts = Array(FixtureBankConnections.accounts.prefix(2))
    accounts[1].name = "Euro account"
    accounts[1].balance = Money(minorUnits: 0, currency: CurrencyCode("EUR")!)
    return accounts
  }()

  @State private var store = TransactionEditingStore(
    client: SureAPIClient(transport: SureAPITransport(
      baseURL: URL(string: "https://sure.example")!, dataTransport: CurrencyResponse(),
      authorizer: UnauthenticatedRequestAuthorizer()
    )), accounts: { Self.accounts }, didChange: { _ in }
  )

  var body: some View {
    TransactionEditorView(store: store, target: .new(accountID: Self.accounts[0].id))
  }
}

private struct CurrencyResponse: HTTPDataTransport {
  func data(for request: URLRequest) async throws -> (Data, URLResponse) {
    guard request.httpMethod == "POST", let url = request.url,
          let data = request.httpBody else { throw URLError(.unsupportedURL) }
    struct Input: Decodable {
      struct Fields: Decodable {
        let currency: String
        let accountID: UUID
        let amount: Decimal
        enum CodingKeys: String, CodingKey {
          case currency, amount
          case accountID = "account_id"
        }
      }
      let transaction: Fields
    }
    let input = try JSONDecoder().decode(Input.self, from: data)
    guard input.transaction.currency == "EUR",
          input.transaction.accountID == FixtureBankConnections.accounts[1].id,
          input.transaction.amount == Decimal(1235) / 100 else { throw URLError(.badServerResponse) }
    let answer = """
    {"id":"00000000-0000-4000-8000-000000000301","date":"2026-08-27","amount":"$12.35","amount_cents":1235,
     "currency":"USD","name":"Cafe","classification":"expense","tags":[],
     "account":{"id":"\(input.transaction.accountID)","name":"Euro account","account_type":"depository"},
     "created_at":"2026-08-27T10:00:00Z","updated_at":"2026-08-27T10:00:00Z"}
    """
    return (Data(answer.utf8), HTTPURLResponse(url: url, statusCode: 201, httpVersion: nil, headerFields: nil)!)
  }
}
