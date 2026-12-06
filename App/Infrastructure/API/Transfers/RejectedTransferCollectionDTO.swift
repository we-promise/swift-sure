import Foundation

struct RejectedTransferCollectionDTO: Decodable {
  var rejectedTransfers: [RejectedTransferDTO]
  var pagination: PaginationDTO

  struct RejectedTransferDTO: Decodable {
    var id: UUID
    var inflowTransaction: TransferTransactionSideDTO
    var outflowTransaction: TransferTransactionSideDTO

    enum CodingKeys: String, CodingKey {
      case id
      case inflowTransaction = "inflow_transaction"
      case outflowTransaction = "outflow_transaction"
    }
  }

  enum CodingKeys: String, CodingKey {
    case rejectedTransfers = "rejected_transfers"
    case pagination
  }
}
