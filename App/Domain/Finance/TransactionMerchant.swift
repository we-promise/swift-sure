import Foundation

/// Who a transaction was with, as Sure knows them.
struct TransactionMerchant: Equatable, Identifiable, Sendable {
  var id: UUID
  var name: String
  var logoURL: URL? = nil
}
