import SwiftUI

/// Every time a rule ran, newest first, across all rules.
struct RuleRunsView: View {
  var store: RulesStore

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        RuleRunsList(store: store, scope: .all)
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle("Run history")
    #if os(iOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
    .task { await store.loadRuns(.all) }
    .refreshable { await store.loadRuns(.all) }
  }
}
