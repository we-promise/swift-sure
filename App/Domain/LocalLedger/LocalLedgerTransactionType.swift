/// The kind of movement a ledger transaction records.
///
/// Raw values are stored on disk. Renaming one is a schema migration.
enum LocalLedgerTransactionType: String, CaseIterable, Equatable, Sendable {
  case adjustment
  case atm
  case billPayment = "bill_payment"
  case check
  case deposit
  case directDebit = "direct_debit"
  case directDeposit = "direct_deposit"
  case dividend
  case fee
  case interest
  case loan
  case pointOfSale = "point_of_sale"
  case refund
  case standingOrder = "standing_order"
  case transfer
  case unknown
  case withdrawal
}
