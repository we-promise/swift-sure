import Foundation

/// Whether what the screens show is Sure's latest answer, and if not, why.
/// The app says this once, for every screen, instead of each screen saying
/// it in its own words.
enum SyncStatus: Equatable, Sendable {
  /// Every read came back. Nothing needs saying.
  case current
  /// Home restored net worth before Sure answered.
  case downloadedBalance(since: Date)
  /// Sure couldn't be reached. `since` is when the oldest shown data came in.
  case offline(since: Date?)
  /// Sure answered, but some reads failed, so some data is older.
  case behind(since: Date?)
  /// The subscription that pays for syncing has ended. Downloaded data stays.
  case paused(since: Date?)
  /// Sure no longer accepts the saved sign-in.
  case signInNeeded

  /// One shown resource: whether it holds data, how its last read went,
  /// and when what it holds came in.
  struct Read: Equatable, Sendable {
    var hasValue: Bool
    var failure: DataFailure?
    var fetchedAt: Date?
  }

  /// Only reads that put data on screen count. A read that failed with
  /// nothing to show is that screen's own failure, shown in place.
  static func resolve(_ reads: [Read]) -> SyncStatus {
    let failed = reads.filter { read in
      guard read.hasValue, let failure = read.failure else { return false }
      return failure != .cancelled
    }
    guard !failed.isEmpty else { return .current }
    let since = failed.compactMap(\.fetchedAt).min()
    let failures = Set(failed.compactMap(\.failure))
    if failures.contains(.authentication) { return .signInNeeded }
    if failures.contains(.subscription) { return .paused(since: since) }
    if failures.contains(.offline) { return .offline(since: since) }
    return .behind(since: since)
  }

  var isCurrent: Bool { self == .current }

  /// The same kind of problem, whatever its time. Hiding the capsule lasts
  /// until the kind changes, not until the time moves on.
  var kind: Int {
    switch self {
    case .current: 0
    case .offline: 1
    case .behind: 2
    case .paused: 3
    case .signInNeeded: 4
    case .downloadedBalance: 5
    }
  }

  var since: Date? {
    switch self {
    case .offline(let since), .behind(let since), .paused(let since): since
    case .downloadedBalance(let since): since
    case .current, .signInNeeded: nil
    }
  }
}
