import Foundation

/// Stored both with the window and as the latest-download pointer. The
/// protected entry carries the coverage, while the file name stays opaque.
struct TransactionWindowPointer: Codable, Sendable {
  let accountID: UUID?
  let start: LocalDate
  let end: LocalDate

  init(_ request: TransactionHistoryRequest) {
    accountID = request.accountID
    start = request.startDate
    end = request.endDate
  }

  var request: TransactionHistoryRequest? {
    guard let window = try? TransactionDateWindow(startDate: start, endDate: end) else { return nil }
    return .init(accountID: accountID, dateWindow: window)
  }
}
