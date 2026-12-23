import Foundation

/// What a write did to one tag, so transactions already on screen can follow.
enum TagChange: Equatable, Sendable {
  case renamed(TransactionTag)
  /// Deleted on the server, so it comes off every transaction.
  case removed(UUID)
}

extension FinanceTransaction {
  /// The transaction with the change made to its own copy of the tag. A
  /// transaction that does not carry the tag comes back as it was.
  func applying(_ change: TagChange) -> FinanceTransaction {
    var copy = self
    switch change {
    case .renamed(let tag):
      guard let index = detail.tagIDs.firstIndex(of: tag.id), detail.tags.indices.contains(index) else { return self }
      copy.detail.tags[index] = tag.name
    case .removed(let id):
      guard let index = detail.tagIDs.firstIndex(of: id) else { return self }
      copy.detail.tagIDs.remove(at: index)
      if copy.detail.tags.indices.contains(index) { copy.detail.tags.remove(at: index) }
    }
    return copy
  }
}
