import Foundation

/// A snapshot for the decision, never an authority to upload. Approval must
/// still match the live session and the accounts Wallet currently exposes.
struct WalletSharingReview: Equatable, Identifiable, Sendable {
  let serverURL: URL
  let connectionID: String
  let accounts: [LocalFinancialAccount]
  var id: String { connectionID }
  var destination: UploadDestination { UploadDestination(serverURL: serverURL, connectionID: connectionID) }

  func selection(_ ids: Set<UUID>, from current: [LocalFinancialAccount]) -> [LocalFinancialAccount]? {
    guard !ids.isEmpty else { return nil }
    let selected = current.filter { ids.contains($0.id) }
    guard selected.count == ids.count, Set(selected.map(\.id)) == ids else { return nil }
    for account in selected {
      guard let displayed = accounts.first(where: { $0.id == account.id }),
            displayed.name == account.name, displayed.institutionName == account.institutionName,
            displayed.kind == account.kind else { return nil }
    }
    return selected
  }
}
