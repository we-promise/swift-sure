/// Where a ledger transaction is in its lifecycle.
///
/// Raw values are stored on disk. Renaming one is a schema migration.
enum LocalLedgerTransactionStatus: String, CaseIterable, Equatable, Sendable {
  case authorized
  case pending
  case booked
  case memo
  case rejected
  case unknown

  /// Not settled yet, so the amount can still change.
  var isPending: Bool { self == .authorized || self == .pending }

  /// Memo and rejected entries never moved money, so account activity leaves
  /// them out. An unrecognized status is left out rather than guessed at.
  var countsAsActivity: Bool {
    switch self {
    case .authorized, .pending, .booked: true
    case .memo, .rejected, .unknown: false
    }
  }
}
