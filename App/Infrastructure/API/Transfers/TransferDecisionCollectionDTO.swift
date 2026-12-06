import Foundation

struct TransferDecisionCollectionDTO: Decodable {
  var transfers: [TransferDecisionDTO]
  var pagination: PaginationDTO

  struct TransferDecisionDTO: Decodable {
    var id: UUID
    var status: String
    var date: LocalDate
    /// Never negative, in the currency's minor units.
    var amountCents: Int64
    var currency: String
    var transferType: String
    var notes: String?
    var inflowTransaction: TransferTransactionSideDTO
    var outflowTransaction: TransferTransactionSideDTO

    enum CodingKeys: String, CodingKey {
      case id, status, date, currency, notes
      case amountCents = "amount_cents"
      case transferType = "transfer_type"
      case inflowTransaction = "inflow_transaction"
      case outflowTransaction = "outflow_transaction"
    }
  }
}
