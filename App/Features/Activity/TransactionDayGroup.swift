/// A run of transactions that share a date, for a list split by day.
struct TransactionDayGroup: Equatable, Identifiable {
  var date: LocalDate
  var transactions: [FinanceTransaction]

  var id: LocalDate { date }

  /// Splits transactions by date, keeping the order they arrive in. The
  /// history store sorts newest first, so days come out newest first too.
  static func groups(from transactions: [FinanceTransaction]) -> [TransactionDayGroup] {
    var result: [TransactionDayGroup] = []
    var position: [LocalDate: Int] = [:]
    for transaction in transactions {
      if let index = position[transaction.date] {
        result[index].transactions.append(transaction)
      } else {
        position[transaction.date] = result.count
        result.append(TransactionDayGroup(date: transaction.date, transactions: [transaction]))
      }
    }
    return result
  }
}
