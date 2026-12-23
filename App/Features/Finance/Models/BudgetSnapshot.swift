/// One complete budget read. A legacy download may have rows alone.
struct BudgetSnapshot {
  var categories: [BudgetCategory] = []
  var overview: BudgetOverview?

  var isEmpty: Bool { categories.isEmpty && overview == nil }
}
