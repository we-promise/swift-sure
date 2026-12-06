import SwiftUI

/// One account's holdings and trades, read from Sure for that account alone.
struct InvestmentAccountView: View {
  @State private var store: InvestmentsStore
  private let name: String

  init(parent: InvestmentsStore, accountID: UUID, name: String) {
    _store = State(initialValue: parent.scoped(to: accountID))
    self.name = name
  }

  var body: some View {
    InvestmentsListView(store: store, title: Text(name))
  }
}
