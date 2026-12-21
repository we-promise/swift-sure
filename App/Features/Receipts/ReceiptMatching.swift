import SwiftUI

/// Run outside the tab stacks so badges also update while Receipts is closed.
struct ReceiptMatching: ViewModifier {
  @Environment(\.receiptStore) private var store
  @Environment(\.receiptActivity) private var activity
  var recent: [FinanceTransaction]

  private struct Input: Equatable {
    let connection: String?
    let revision: Int
    let recent: [FinanceTransaction]
  }

  func body(content: Content) -> some View {
    content.task(id: Input(connection: activity?.connectionID, revision: store?.revision ?? 0, recent: recent)) {
      await store?.match(activity)
    }
  }
}
