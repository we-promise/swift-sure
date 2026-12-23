import Foundation

/// `Budget` in Sure's OpenAPI document, from `GET /api/v1/budgets/{id}`: the
/// whole-month figures the budget collection leaves out. Only the integer
/// minor-unit fields are read; none of them is required by the contract.
struct BudgetDetailDTO: Decodable {
  var id: UUID
  var startDate: LocalDate
  var endDate: LocalDate
  var current: Bool
  var availableToSpendCents: Int64?
  var currency: String
  var budgetedSpendingCents: Int64?
  var expectedIncomeCents: Int64?
  var actualSpendingCents: Int64?
  var actualIncomeCents: Int64?
  var availableToAllocateCents: Int64?

  private enum CodingKeys: String, CodingKey {
    case id, currency, current
    case startDate = "start_date"
    case endDate = "end_date"
    case availableToSpendCents = "available_to_spend_cents"
    case budgetedSpendingCents = "budgeted_spending_cents"
    case expectedIncomeCents = "expected_income_cents"
    case actualSpendingCents = "actual_spending_cents"
    case actualIncomeCents = "actual_income_cents"
    case availableToAllocateCents = "available_to_allocate_cents"
  }

  /// Sure's values keep their sign: what is left to allocate is negative when
  /// the categories were given more than the budget.
  func overview(matching budget: BudgetDTO) throws -> BudgetOverview {
    guard current, id == budget.id, currency == budget.currency,
          startDate == budget.startDate, endDate == budget.endDate, startDate <= endDate,
          let currencyCode = CurrencyCode(currency) else {
      throw SureAPIError.decoding
    }
    let figures = [
      budgetedSpendingCents, expectedIncomeCents, actualSpendingCents, actualIncomeCents,
      availableToAllocateCents, availableToSpendCents
    ]
    // The one value whose size cannot be taken is not an amount.
    guard !figures.contains(Int64.min) else { throw SureAPIError.decoding }
    func money(_ cents: Int64?) -> Money? {
      cents.map { Money(minorUnits: $0, currency: currencyCode) }
    }
    return BudgetOverview(
      budgetID: id, startDate: startDate, endDate: endDate, currency: currencyCode,
      expectedIncome: money(expectedIncomeCents),
      actualIncome: money(actualIncomeCents),
      budgetedSpending: money(budgetedSpendingCents),
      actualSpending: money(actualSpendingCents),
      availableToAllocate: money(availableToAllocateCents),
      availableToSpend: money(availableToSpendCents)
    )
  }
}
