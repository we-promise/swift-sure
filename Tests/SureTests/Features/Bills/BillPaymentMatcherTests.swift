import Foundation
import Testing
@testable import Sure

@MainActor
@Suite("Evidence of bill payment")
struct BillPaymentMatcherTests {
  private func bill(_ index: Int = 1, name: String = "Rent", day: Int = 10) -> Bill {
    var result = BillFixture.bill(index, name, day: day)
    result.paymentURL = URL(string: "https://biller.example/pay")
    return result
  }

  private func verify(_ bills: [Bill], _ payments: [FinanceTransaction], paid: Set<UUID>) {
    let statuses = BillSchedule.statuses(bills: bills, transactions: payments,
      now: BillFixture.now, calendar: BillFixture.calendar)
    let snapshot = BillsStore.Snapshot(statuses: statuses, others: [], suggestions: [])
    #expect(statuses.count == bills.count)
    #expect(Set(snapshot.paid.map(\.id)) == paid)
    let remaining = bills.count - paid.count
    let total = Money(minorUnits: 10_000 * Int64(remaining), currency: BillFixture.usd)
    #expect(BillsStore.Snapshot.total(snapshot.unpaid) == (remaining == 0 ? nil : FinanceFormatters.currency(total)))
    var seen: Set<UUID> = []
    for status in statuses {
      let link = status.bill.paymentLink(for: status)
      #expect(link == (paid.contains(status.id) ? nil : status.bill.paymentURL))
      if case .paid(let payment) = status.state {
        #expect(seen.insert(payment.id).inserted)
      }
    }
  }

  @Test("Stable merchant IDs override a renamed title and disqualify a conflicting ID")
  func identities() {
    var rent = bill()
    rent.merchantID = BillFixture.id(77)
    var other = bill(2)
    other.merchantID = BillFixture.id(78)
    var payment = BillFixture.payment(1, day: 10)
    payment.detail.merchantID = rent.merchantID
    verify([other], [payment], paid: [])
    payment.merchant = "Statement description"
    verify([other, rent], [payment], paid: [rent.id])
    verify([rent, other], [payment], paid: [rent.id])
  }

  @Test("A named merchant beats a conflicting title. Without IDs a payee must match exactly")
  func payee() {
    var rent = bill(name: "Apartment")
    rent.merchantName = "Brook Street"
    var payment = BillFixture.payment(1, day: 10)
    payment.merchant = "Apartment"
    payment.detail.merchantName = "Supermarket"
    verify([rent], [payment], paid: [])
    payment.detail.merchantName = "Brook Street East"
    verify([rent], [payment], paid: [])
    payment.detail.merchantName = "  BROOK  street\n"
    verify([rent], [payment], paid: [rent.id])
    rent.accountID = nil
    verify([rent], [payment], paid: [])
    for generic in ["", "  ", "Payment", "Unnamed", "1234"] {
      payment.merchant = generic
      payment.detail.merchantName = nil
      verify([bill(name: generic)], [payment], paid: [])
    }
  }

  @Test("One payment cannot disambiguate identical bills, two distinct payments cover both")
  func identical() {
    let first = bill()
    let second = bill(2)
    let one = BillFixture.payment(1, day: 10)
    let two = BillFixture.payment(2, day: 10)
    verify([first, second], [one], paid: [])
    verify([second, first], [one, one], paid: [])
    verify([first, second], [one, two], paid: [first.id, second.id])
    verify([second, first], [two, one], paid: [first.id, second.id])
    verify([first], [one, two], paid: [])
  }

  @Test("A tie stays open and an earlier bill cannot take the closer bill's payment")
  func competing() {
    let early = bill(day: 8)
    let later = bill(2, day: 12)
    verify([early, later], [BillFixture.payment(1, day: 10)], paid: [])
    verify([early, later], [BillFixture.payment(1, day: 12)], paid: [later.id])
    var explicit = early
    explicit.merchantID = BillFixture.id(13)
    var payment = BillFixture.payment(1, day: 12)
    payment.detail.merchantID = explicit.merchantID
    verify([later, explicit], [payment], paid: [explicit.id])
  }

  @Test("Refunds, future dates, pending entries, transfers and split parents are not payments")
  func ineligible() {
    let rent = bill()
    let refund = BillFixture.payment(1, day: 10, income: true)
    let future = BillFixture.payment(2, day: 16)
    verify([rent], [refund, future], paid: [])
    for flag in [\TransactionDetail.isTransfer, \.movesBetweenAccounts, \.isSplitParent, \.isPending] {
      var payment = BillFixture.payment(3, day: 10)
      payment.detail[keyPath: flag] = true
      verify([rent], [payment], paid: [])
    }
    var transfer = rent
    transfer.kind = .transfer
    verify([transfer], [BillFixture.payment(4, day: 10)], paid: [])
  }

  @Test("A late feed updates the total and hides the link while Sure's schedule still lags")
  func lateFeed() throws {
    var rent = bill()
    rent.nextExpectedDate = try LocalDate(year: 2026, month: 8, day: 10)
    verify([rent], [], paid: [])
    verify([rent], [BillFixture.payment(1, day: 13)], paid: [rent.id])
  }
}
