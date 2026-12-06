import SwiftUI

/// Investments on the Sure server: what each account holds and the trades
/// of the last year.
struct InvestmentsView: View {
  @Environment(\.investmentsStore) private var store
  var hasSyncAccess: Bool

  var body: some View {
    if let store {
      InvestmentsListView(store: store, title: Text("Investments"))
    } else {
      ScrollView {
        SureServerRow(hasSyncAccess: hasSyncAccess, signedOutDetail: "Sign in to see your holdings and trades.")
          .frame(maxWidth: 640, alignment: .leading)
          .frame(maxWidth: .infinity)
          .padding(.horizontal, SureTheme.margin)
          .padding(.bottom, SureTheme.gap)
      }
      .screenBackground()
      .navigationTitle("Investments")
      #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
      #endif
    }
  }
}

extension EnvironmentValues {
  /// Nil while no Sure server is connected: investments come from Sure.
  @Entry var investmentsStore: InvestmentsStore? = nil
}
