import Foundation

/// The words for a sync, kept apart from the view so they can be tested.
enum SyncStatusText {
  static func title(for sync: SyncRecord) -> String {
    sync.subjectName ?? String(localized: "Sure")
  }

  static func detail(for sync: SyncRecord, now: Date) -> String {
    switch sync.status {
    case .pending:
      return String(localized: "Waiting to start")
    case .syncing:
      return String(localized: "Syncing now")
    case .completed:
      return String(localized: "Finished \(ago(sync.finishedAt ?? sync.createdAt, now: now))")
    case .failed:
      return String(localized: "Failed \(ago(sync.finishedAt ?? sync.createdAt, now: now))")
    case .stale:
      return String(localized: "Stopped before it finished · started \(ago(sync.startedAt ?? sync.createdAt, now: now))")
    }
  }

  /// Said under the list when Sure has more syncs than one page holds.
  static func more(total: Int) -> String? {
    total > 100 ? String(localized: "Sure has kept \(total) syncs. Only the newest are listed.") : nil
  }

  private static func ago(_ date: Date, now: Date) -> String {
    guard now.timeIntervalSince(date) >= 60 else { return String(localized: "just now") }
    let formatter = RelativeDateTimeFormatter()
    formatter.dateTimeStyle = .named
    return formatter.localizedString(for: date, relativeTo: now)
  }
}
