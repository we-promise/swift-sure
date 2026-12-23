import Foundation

/// What is known about a transaction beyond its row in a list. Every part is
/// optional: Sure and Apple Wallet each know different things.
struct TransactionDetail: Equatable, Sendable {
  enum Source: String, Equatable, Sendable {
    case sure
    case wallet
  }

  var source: Source?
  var accountName: String?
  /// Sure's identifier for the category, for moving the transaction to another.
  var categoryID: UUID?
  /// The merchant, when the transaction's title is something else.
  var merchantName: String?
  var merchantLogoURL: URL? = nil
  /// The bank's own line for the transaction, when the title is the merchant.
  var statementDescription: String?
  var notes: String?
  var tags: [String] = []
  /// Authorized or pending: the amount can still change.
  var isPending = false
  /// Sure's identifier for the merchant, for setting another.
  var merchantID: UUID?
  /// Sure's identifiers for `tags`, in the same order. Empty when the source
  /// gives names only.
  var tagIDs: [UUID] = []
  var storedMagnitude: Decimal?
  var isSplitParent = false
  var isTransfer = false
  /// Sure can classify a movement even without a paired transfer object.
  var movesBetweenAccounts = false
}
