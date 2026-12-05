import Foundation
import Testing
@testable import Sure

@Suite("Transaction facts")
struct TransactionFactsTests {
  private let account = UUID(uuidString: "00000000-0000-4000-8000-000000000a01")!

  private func transaction(
    _ number: Int, _ merchant: String, day: Int, detail: TransactionDetail = TransactionDetail()
  ) throws -> FinanceTransaction {
    FinanceTransaction(
      id: UUID(uuidString: "00000000-0000-4000-8000-000000000b\(String(format: "%02d", number))")!,
      merchant: merchant, category: "Coffee", symbol: "cup.and.saucer",
      date: try LocalDate(year: 2024, month: 2, day: day),
      amount: Money(minorUnits: 650, currency: CurrencyCode("USD")!), kind: .expense,
      accountID: account, detail: detail
    )
  }

  @Test("A bare transaction lists only its date and category")
  func bare() throws {
    let facts = TransactionFacts(transaction: try transaction(1, "Cafe", day: 15), accountName: nil).facts

    #expect(facts.map(\.label) == ["Date", "Category"])
    #expect(facts.last?.value == "Coffee")
  }

  @Test("Everything known is listed, in a fixed order")
  func full() throws {
    let detail = TransactionDetail(
      source: .wallet, accountName: "Apple Card", merchantName: "Blue Bottle Coffee",
      statementDescription: "SQ *BLUE BOTTLE", tags: ["Work", "Treat"], isPending: true
    )
    let facts = TransactionFacts(transaction: try transaction(1, "Cafe", day: 15, detail: detail), accountName: "Ignored").facts

    #expect(facts.map(\.label) == [
      "Date", "Status", "Account", "Category", "Merchant", "On your statement", "Tags", "From"
    ])
    #expect(facts.map(\.value).dropFirst() == [
      "Pending", "Apple Card", "Coffee", "Blue Bottle Coffee", "SQ *BLUE BOTTLE", "Work, Treat", "Apple Wallet"
    ])
  }

  @Test("The account name is looked up when the transaction carries none")
  func accountFallback() throws {
    let facts = TransactionFacts(transaction: try transaction(1, "Cafe", day: 15), accountName: "Apple Cash").facts

    #expect(facts.first { $0.label == "Account" }?.value == "Apple Cash")
  }

  @Test("Others like it share the title, leave itself out and come newest first")
  func others() throws {
    let opened = try transaction(1, "Blue Bottle", day: 10)
    let list = [
      opened,
      try transaction(2, "blue bottle", day: 12),
      try transaction(3, "Philz", day: 13),
      try transaction(4, "Blue Bottle", day: 14),
      try transaction(5, "Blue Bottle", day: 3)
    ]

    #expect(TransactionFacts.others(like: opened, in: list).map(\.date.day) == [14, 12, 3])
    #expect(TransactionFacts.others(like: opened, in: list, limit: 1).map(\.date.day) == [14])
  }
}
