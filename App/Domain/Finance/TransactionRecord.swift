import Foundation

struct TransactionRecord: Equatable, Sendable {
  var id: UUID
  var accountID: UUID
  var accountName: String? = nil
  var name: String
  var categoryID: UUID? = nil
  var categoryName: String?
  var merchantName: String?
  var merchantLogoURL: URL? = nil
  var date: LocalDate
  var signedAmount: Money
  var classification: TransactionClassification
  var notes: String? = nil
  var tags: [String] = []
  var merchantID: UUID? = nil
  /// One for each of `tags`, in the same order.
  var tagIDs: [UUID] = []
  /// Unrounded magnitude in this transaction's currency. Direction comes from classification.
  var storedMagnitude: Decimal?
  var isSplitParent = false
  var isTransfer = false
  /// Sure can classify a movement even without a paired transfer object.
  var movesBetweenAccounts = false
}
