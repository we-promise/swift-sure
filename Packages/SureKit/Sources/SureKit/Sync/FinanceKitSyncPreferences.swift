@MainActor
public protocol FinanceKitSyncPreferences: AnyObject {
  /// The visible switch belongs to this session. Only a reviewed grant permits uploads.
  var consentAcknowledged: Bool? { get set }
  var consentWithdrawalPending: Bool { get set }
}
