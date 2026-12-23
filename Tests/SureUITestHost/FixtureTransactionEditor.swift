import SwiftUI
import SureKit

/// A USD family with a second account in EUR. The server deliberately returns USD.
struct FixtureTransactionEditor: View {
  let editing: Bool
  var splitParent = true
  @State private var confirmed: FinanceTransaction?
  @State private var checkedActivity = false

  private var target: TransactionEditorView.Target {
    guard editing else { return .new(accountID: Self.accounts[0].id) }
    var row = FixtureActivity.transactions[1]
    row.amount = Money(minorUnits: 1_235, currency: CurrencyCode("USD")!)
    row.detail = TransactionDetail(source: .sure, categoryID: Self.accounts[0].id,
      storedMagnitude: splitParent ? Decimal(string: "12.3456") : nil, isSplitParent: splitParent)
    return .existing(row)
  }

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
    if checkedActivity {
      Text("Checking Activity")
    } else if let confirmed, editing {
      Text(confirmed.detail.notes ?? "")
    } else {
      TransactionEditorView(store: store, target: target, checkActivity: { checkedActivity = true }, onDone: { result in
        if case .saved(let saved) = result { confirmed = saved }
      })
    }
  }
}

private actor CurrencyResponse: HTTPDataTransport {
  private var lostReference: UUID?

  func data(for request: URLRequest) async throws -> (Data, URLResponse) {
    guard let url = request.url,
          let data = request.httpBody else { throw URLError(.unsupportedURL) }
    if request.httpMethod == "PATCH" {
      let fields = try JSONDecoder().decode([String: [String: String]].self, from: data)
      guard fields == ["transaction": ["notes": "Reviewed"]] else { throw URLError(.badServerResponse) }
      let answer = """
      {"id":"\(url.lastPathComponent)","date":"2024-02-15","amount":"$12.35","amount_cents":1235,
       "currency":"USD","amount_decimal":"12.3456","split_parent":true,"notes":"Reviewed",
       "name":"Whole Foods","classification":"expense","tags":[],
       "account":{"id":"\(FixtureActivity.transactions[1].accountID)","name":"Checking","account_type":"depository"},
       "created_at":"2024-02-15T10:00:00Z","updated_at":"2024-02-15T12:00:00Z"}
      """
      return (Data(answer.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
    guard request.httpMethod == "POST" else { throw URLError(.unsupportedURL) }
    struct Input: Decodable {
      struct Fields: Decodable {
        let currency: String
        let name: String
        let reference: UUID
        let accountID: UUID
        let amount: Decimal
        enum CodingKeys: String, CodingKey {
          case currency, amount, name
          case reference = "external_id"
          case accountID = "account_id"
        }
      }
      let transaction: Fields
    }
    let input = try JSONDecoder().decode(Input.self, from: data)
    let cancelledReply = input.transaction.name == "Cancelled reply"
    if input.transaction.name == "Interrupted" || cancelledReply {
      guard let lostReference else {
        lostReference = input.transaction.reference
        throw URLError(cancelledReply ? .cancelled : .networkConnectionLost)
      }
      guard lostReference == input.transaction.reference else { throw URLError(.badServerResponse) }
    }
    guard input.transaction.currency == "EUR",
          input.transaction.accountID == FixtureBankConnections.accounts[1].id,
          input.transaction.amount == Decimal(1235) / 100 else { throw URLError(.badServerResponse) }
    let answer = """
    {"id":"00000000-0000-4000-8000-000000000301","date":"2026-08-27","amount":"$12.35","amount_cents":1235,
     "currency":"USD","name":"Cafe","classification":"expense","tags":[],
     "account":{"id":"\(input.transaction.accountID)","name":"Euro account","account_type":"depository"},
     "created_at":"2026-08-27T10:00:00Z","updated_at":"2026-08-27T10:00:00Z"}
    """
    return (Data(answer.utf8), HTTPURLResponse(url: url, statusCode: lostReference == nil ? 201 : 200,
      httpVersion: nil, headerFields: nil)!)
  }
}
