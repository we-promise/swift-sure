import SwiftUI

/// When each bank feed last synced, in Settings under the Sure server. Sure
/// syncs a connection as a whole. Accounts shows the same time on an account
/// only where it can tell which connection feeds it (`BankConnectionMatch`).
struct BankConnectionsSection: View {
  var store: BankConnectionsStore

  var body: some View {
    switch store.state {
    case .loaded(let connections) where !connections.isEmpty:
      VStack(alignment: .leading, spacing: 8) {
        SectionHeading("Bank connections")
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
          VStack(spacing: 0) {
            ForEach(Array(connections.enumerated()), id: \.element.id) { index, connection in
              if index > 0 { RowRule(inset: .tile) }
              BankConnectionRow(connection: connection, now: timeline.date)
            }
          }
          .rowGroup()
        }
        Text("Sure syncs each bank as a whole. Accounts added by hand don’t sync.")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .padding(.horizontal, 4)
      }
    case .failed:
      Text("Sync times couldn’t be loaded.")
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
        .padding(.horizontal, 4)
    case .idle, .loading, .loaded, .unavailable:
      // Most people with only hand-entered accounts have no connections, so
      // nothing is held open for them while this loads.
      EmptyView()
    }
  }
}

private struct BankConnectionRow: View {
  var connection: BankConnection
  var now: Date

  var body: some View {
    HStack(spacing: 12) {
      LetterTile(name: connection.name, tint: Tint(name: connection.name), round: true)
      VStack(alignment: .leading, spacing: 2) {
        Text(connection.name)
          .font(SureTheme.body)
          .foregroundStyle(SureTheme.text)
          .lineLimit(1)
        Text(BankConnectionStatusText.detail(for: connection, now: now))
          .font(SureTheme.small)
          .foregroundStyle(connection.needsAttention ? SureTheme.negative : SureTheme.muted)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 8)
      Text(BankConnectionStatusText.accounts(connection.linkedAccountCount))
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
        .monospacedDigit()
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(minHeight: 68)
    .accessibilityElement(children: .combine)
  }
}

/// The words for a connection's sync state, kept apart from the view so they
/// can be tested.
enum BankConnectionStatusText {
  static func detail(for connection: BankConnection, now: Date) -> String {
    let synced = connection.lastSyncedAt.map { ago($0, now: now) }
    switch connection.health {
    case .syncing:
      return String(localized: "Syncing now")
    case .needsReconnect:
      return String(localized: "Sign in again in Sure on the web")
    case .failed:
      guard let synced else { return String(localized: "Last sync failed") }
      return String(localized: "Sync failed · last worked \(synced)")
    case .ok:
      guard let synced else { return String(localized: "Not synced yet") }
      return String(localized: "Synced \(synced)")
    }
  }

  /// The same, short enough to sit beside an account's institution.
  static func short(for connection: BankConnection, now: Date) -> String {
    switch connection.health {
    case .syncing: return String(localized: "Syncing now")
    case .needsReconnect: return String(localized: "Sign in again")
    case .failed: return String(localized: "Sync failed")
    case .ok:
      guard let date = connection.lastSyncedAt else { return String(localized: "Not synced yet") }
      return String(localized: "Synced \(ago(date, now: now))")
    }
  }

  static func accounts(_ count: Int) -> String {
    count == 1 ? String(localized: "1 account") : String(localized: "\(count) accounts")
  }

  private static func ago(_ date: Date, now: Date) -> String {
    guard now.timeIntervalSince(date) >= 60 else { return String(localized: "just now") }
    let formatter = RelativeDateTimeFormatter()
    formatter.dateTimeStyle = .named
    return formatter.localizedString(for: date, relativeTo: now)
  }
}
