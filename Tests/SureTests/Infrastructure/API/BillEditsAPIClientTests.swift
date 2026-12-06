import Foundation
import Testing
@testable import Sure

/// Contract: `PATCH` and `DELETE /api/v1/recurring_transactions/{id}` in the
/// Sure OpenAPI at the revision pinned in `Docs/SureContractBaseline.md`.
@Suite("Bill edits API")
struct BillEditsAPIClientTests {
  private let id = UUID(uuidString: "00000000-0000-4000-8000-000000000401")!

  private var billJSON: String {
    """
    {"id":"00000000-0000-4000-8000-000000000401","amount":"$42.00","amount_cents":4200,"currency":"USD",
     "expected_day_of_month":5,"last_occurrence_date":"2026-08-05","next_expected_date":"2026-09-05",
     "status":"active","occurrence_count":3,"name":"Gym","manual":true,"autopay":true,
     "payment_url":"https://gym.example/pay","notes":"Cancel in May",
     "created_at":"2026-08-15T10:00:00Z","updated_at":"2026-08-15T10:00:00Z"}
    """
  }

  @Test("An edit patches the changed fields and maps the bill Sure answers with")
  func update() async throws {
    let stub = HTTPDataTransportStub([try .http(json: billJSON)])
    let bill = try await RecurringTransactionsAPIClient(transport: transport(stub)).update(id: id, BillChanges(
      dayOfMonth: 5, nextExpectedDate: try LocalDate(year: 2026, month: 9, day: 5),
      autopay: true, notes: "Cancel in May", paymentLink: "gym.example/pay"
    ))

    #expect(bill.id == id)
    #expect(bill.expectedDayOfMonth == 5)
    #expect(bill.autopay)
    #expect(bill.notes == "Cancel in May")
    #expect(bill.paymentURL?.absoluteString == "https://gym.example/pay")

    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "PATCH")
    #expect(request.url?.path == "/api/v1/recurring_transactions/\(id.uuidString.lowercased())")
    #expect(request.url?.query == nil)
    let fields = try body(request)
    #expect(fields.keys.sorted() == ["autopay", "expected_day_of_month", "next_expected_date", "notes", "payment_url"])
    #expect(fields["expected_day_of_month"] as? Int == 5)
    #expect(fields["next_expected_date"] as? String == "2026-09-05")
    #expect(fields["autopay"] as? Bool == true)
    #expect(fields["notes"] as? String == "Cancel in May")
    #expect(fields["payment_url"] as? String == "gym.example/pay")
  }

  @Test("Only what changed is sent; emptied notes go as null and an emptied link as an empty string")
  func updateClears() async throws {
    let stub = HTTPDataTransportStub([try .http(json: billJSON)])
    _ = try await RecurringTransactionsAPIClient(transport: transport(stub))
      .update(id: id, BillChanges(notes: "", paymentLink: ""))

    let fields = try body(try #require(await stub.requests().first))
    #expect(fields.keys.sorted() == ["notes", "payment_url"])
    #expect(fields["notes"] is NSNull)
    #expect(fields["payment_url"] as? String == "")
  }

  @Test("A refused edit keeps its reason: read-only key, validation, or a bill that is gone")
  func updateFailures() async throws {
    let stub = HTTPDataTransportStub([
      try .http(fixture: "error-insufficient-scope", status: 403),
      try .http(fixture: "error-validation", status: 422),
      try .http(json: #"{"error":"not_found"}"#, status: 404)
    ])
    let client = RecurringTransactionsAPIClient(transport: transport(stub))
    await #expect(throws: SureAPIError.forbidden) { _ = try await client.update(id: id, BillChanges(autopay: true)) }
    await #expect(throws: SureAPIError.validation) { _ = try await client.update(id: id, BillChanges(paymentLink: "ftp://x")) }
    await #expect(throws: SureAPIError.notFound) { _ = try await client.update(id: id, BillChanges(autopay: true)) }
  }

  @Test("An answer that is not a bill is not taken as success")
  func updateMalformed() async throws {
    let stub = HTTPDataTransportStub([try .http(json: #"{"id":"00000000-0000-4000-8000-000000000401"}"#)])
    await #expect(throws: (any Error).self) {
      _ = try await RecurringTransactionsAPIClient(transport: transport(stub)).update(id: id, BillChanges(autopay: true))
    }
  }

  @Test("Deleting sends DELETE, and reports a missing bill and a read-only key")
  func delete() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: #"{"message":"Recurring transaction deleted"}"#),
      try .http(json: #"{"error":"not_found"}"#, status: 404),
      try .http(fixture: "error-insufficient-scope", status: 403)
    ])
    let client = RecurringTransactionsAPIClient(transport: transport(stub))
    try await client.delete(id: id)

    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "DELETE")
    #expect(request.url?.path == "/api/v1/recurring_transactions/\(id.uuidString.lowercased())")
    #expect(request.httpBody == nil)
    await #expect(throws: SureAPIError.notFound) { try await client.delete(id: id) }
    await #expect(throws: SureAPIError.forbidden) { try await client.delete(id: id) }
  }

  private func transport(_ stub: HTTPDataTransportStub) -> SureAPITransport {
    SureAPITransport(
      baseURL: URL(string: "https://sure.example")!, dataTransport: stub,
      authorizer: UnauthenticatedRequestAuthorizer()
    )
  }

  private func body(_ request: URLRequest) throws -> [String: Any] {
    let object = try JSONSerialization.jsonObject(with: try #require(request.httpBody)) as? [String: Any]
    return try #require(object?["recurring_transaction"] as? [String: Any])
  }
}
