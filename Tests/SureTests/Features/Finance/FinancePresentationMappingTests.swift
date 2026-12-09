import Foundation
import Testing
@testable import Sure

@Suite("Finance presentation mapping")
struct FinancePresentationMappingTests {
  @Test("Preserves signed account balances and currency")
  func accountMapping() throws {
    let identifier = try #require(UUID(uuidString: "00000000-0000-4000-8000-000000000901"))
    let currency = try #require(CurrencyCode("EUR"))
    let record = AccountRecord(
      id: identifier,
      name: "Travel Card",
      institutionName: nil,
      accountType: "credit_card",
      classification: "liability",
      status: "active",
      balance: Money(minorUnits: -42_015, currency: currency)
    )

    let first = FinancePresentationMapping.account(from: record)
    let second = FinancePresentationMapping.account(from: record)
    #expect(first.id == identifier)
    #expect(first.balance == Money(minorUnits: -42_015, currency: currency))
    #expect(first.displayBalance.amount == Decimal(string: "420.15"))
    #expect(first.kind == .credit)
    #expect(first.institution == "Institution unavailable")
    #expect(first.tintName == second.tintName)
  }

  @Test("Account cards show debts negative and credit balances positive without changing server amounts",
    arguments: [Int64(42_015), -42_015, 0, Int64.max, Int64.min], ["USD", "JPY", "KWD"])
  func liabilityDisplay(amount: Int64, code: String) throws {
    let currency = try #require(CurrencyCode(code))
    var record = AccountRecord(id: UUID(), name: "Card", institutionName: nil,
      accountType: "credit_card", classification: "liability", status: "active",
      balance: Money(minorUnits: amount, currency: currency))
    let liability = FinancePresentationMapping.account(from: record)
    #expect(liability.balance == record.balance)
    #expect(liability.displayBalance.amount == -record.balance.decimalValue)
    #expect(liability.displayBalance.currency == currency)
    record.classification = "asset"
    #expect(FinancePresentationMapping.account(from: record).displayBalance.amount == record.balance.decimalValue)
  }

  @Test("Bridges transaction sign, account, date, and currency without inventing values")
  func transactionMapping() throws {
    let identifier = try #require(UUID(uuidString: "00000000-0000-4000-8000-000000000902"))
    let accountID = try #require(UUID(uuidString: "00000000-0000-4000-8000-000000000901"))
    let currency = try #require(CurrencyCode("KWD"))
    let record = TransactionRecord(
      id: identifier,
      accountID: accountID,
      name: "Card purchase",
      categoryName: "Dining",
      merchantName: "Synthetic Merchant",
      merchantLogoURL: URL(string: "https://images.example.com/logo.png"),
      date: try LocalDate(year: 2026, month: 8, day: 28),
      signedAmount: Money(minorUnits: -12_345, currency: currency),
      classification: .expense
    )

    let transaction = try FinancePresentationMapping.transaction(from: record)
    #expect(transaction.id == identifier)
    #expect(transaction.detail.merchantLogoURL == record.merchantLogoURL)
    #expect(transaction.merchant == "Card purchase")
    #expect(transaction.date == record.date)
    #expect(transaction.amount == Money(minorUnits: 12_345, currency: currency))
    #expect(transaction.kind == .expense)
    #expect(transaction.accountID == accountID)
  }

  @Test("Carries the account, merchant, notes and tags for the detail screen")
  func transactionDetail() throws {
    let currency = try #require(CurrencyCode("USD"))
    var record = TransactionRecord(
      id: try #require(UUID(uuidString: "00000000-0000-4000-8000-000000000905")),
      accountID: try #require(UUID(uuidString: "00000000-0000-4000-8000-000000000906")),
      accountName: "Everyday Checking",
      name: "SQ *BLUE BOTTLE",
      categoryName: "Coffee",
      merchantName: "Blue Bottle Coffee",
      date: try LocalDate(year: 2026, month: 8, day: 28),
      signedAmount: Money(minorUnits: -650, currency: currency),
      classification: .expense,
      notes: "  With Sam  \n",
      tags: ["Work", "Reimbursable"]
    )

    let detail = try FinancePresentationMapping.transaction(from: record).detail
    #expect(detail == TransactionDetail(
      source: .sure, accountName: "Everyday Checking", merchantName: "Blue Bottle Coffee",
      notes: "With Sam", tags: ["Work", "Reimbursable"]
    ))

    // A merchant that only repeats the title, and blank notes, add nothing.
    record.merchantName = "SQ *BLUE BOTTLE"
    record.notes = "   "
    let plain = try FinancePresentationMapping.transaction(from: record).detail
    #expect(plain.merchantName == nil)
    #expect(plain.notes == nil)
  }

  @Test("Rejects a classification whose sign contradicts the contract")
  func inconsistentTransactionSign() throws {
    let currency = try #require(CurrencyCode("USD"))
    let record = TransactionRecord(
      id: try #require(UUID(uuidString: "00000000-0000-4000-8000-000000000903")),
      accountID: try #require(UUID(uuidString: "00000000-0000-4000-8000-000000000904")),
      name: "Invalid expense",
      categoryName: nil,
      merchantName: nil,
      date: try LocalDate(year: 2026, month: 8, day: 28),
      signedAmount: Money(minorUnits: 100, currency: currency),
      classification: .expense
    )

    #expect(throws: SureAPIError.decoding) {
      _ = try FinancePresentationMapping.transaction(from: record)
    }
  }
}
