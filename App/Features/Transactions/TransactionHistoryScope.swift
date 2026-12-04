import Foundation

enum TransactionHistoryScope: Equatable, Sendable {
  case account(id: UUID, name: String)
  case recentActivity
  /// Every account, as the Activity tab lists it.
  case allActivity

  var accountID: UUID? {
    switch self {
    case .account(let id, _): id
    case .recentActivity, .allActivity: nil
    }
  }

  var dayCount: Int {
    switch self {
    case .account, .allActivity: 31
    case .recentActivity: 7
    }
  }

  var navigationTitle: String {
    switch self {
    case .account(_, let name): name
    case .recentActivity: "Recent activity"
    case .allActivity: "Activity"
    }
  }

  var periodLabel: String {
    "Last \(dayCount) days"
  }

  var emptyTitle: String {
    switch self {
    case .account: "No transactions"
    case .recentActivity: "No recent activity"
    case .allActivity: "No activity"
    }
  }

  var emptyDescription: String {
    switch self {
    case .account(_, let name):
      "No transactions were found for \(name) in the last 31 days."
    case .recentActivity:
      "No transactions were found in the last 7 days."
    case .allActivity:
      "No transactions were found in the last 31 days."
    }
  }
}
