import Foundation

/// Turns a stored ledger transaction into the row the transaction list shows.
struct LocalLedgerTransactionPresentationMapper {
  func map(_ transaction: LocalLedgerTransaction, calendar: Calendar) throws -> FinanceTransaction {
    try LocalFinancialTransactionMapper().map(
      id: transaction.id,
      accountID: transaction.accountID,
      merchantName: transaction.merchantName,
      description: transaction.transactionDescription,
      category: categoryName(for: transaction.type),
      date: transaction.effectiveDate,
      amount: transaction.amount.decimalValue,
      currencyCode: transaction.amount.currency.rawValue,
      isCredit: transaction.isCredit,
      isPending: transaction.status.isPending,
      calendar: calendar
    )
  }

  func categoryName(for type: LocalLedgerTransactionType) -> String {
    switch type {
    case .adjustment: "Adjustment"
    case .atm: "ATM"
    case .billPayment: "Bill Payment"
    case .check: "Check"
    case .deposit: "Deposit"
    case .directDebit: "Direct Debit"
    case .directDeposit: "Direct Deposit"
    case .dividend: "Dividend"
    case .fee: "Fee"
    case .interest: "Interest"
    case .loan: "Loan"
    case .pointOfSale: "Purchase"
    case .refund: "Refund"
    case .standingOrder: "Standing Order"
    case .transfer: "Transfer"
    case .unknown: "Uncategorized"
    case .withdrawal: "Withdrawal"
    }
  }
}
