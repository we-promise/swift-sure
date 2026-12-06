import Foundation

/// One account's balance history between two dates, in one currency.
struct AccountBalanceRequest: Equatable, Sendable {
  var accountID: UUID
  var currency: CurrencyCode
  var startDate: LocalDate
  var endDate: LocalDate
}
