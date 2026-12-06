import SwiftUI

/// Sure's rules, in plain words, and the way to their run history. Read-only:
/// rules are made and changed in Sure on the web.
struct RulesView: View {
  @Environment(\.rulesStore) private var store
  var hasSyncAccess: Bool

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        if let store {
          switch store.state {
          case .idle, .loading:
            LoadingLines(count: 4, label: "Loading rules…", style: .rows)
              .cardSurface()
          case .failed(let message):
            Notice(message, retry: { await store.load() })
          case .loaded(let rules):
            content(rules, store: store)
          }
        } else {
          SureServerRow(hasSyncAccess: hasSyncAccess, signedOutDetail: "Sign in to see the rules Sure runs on your transactions.")
        }
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle("Rules")
    #if os(iOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
    .task {
      if store?.state == .idle { await store?.load() }
    }
    .refreshable { await store?.load() }
  }

  @ViewBuilder
  private func content(_ rules: [TransactionRule], store: RulesStore) -> some View {
    if rules.isEmpty {
      Text("No rules yet. Make one in Sure on the web and it shows up here.")
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    } else {
      let names = store.names
      VStack(spacing: 0) {
        ForEach(Array(rules.enumerated()), id: \.element.id) { index, rule in
          if index > 0 { RowRule(inset: .text) }
          NavigationLink {
            RuleDetailView(store: store, opened: rule)
          } label: {
            RuleRow(rule: rule, names: names)
          }
        }
      }
      .buttonStyle(RowButtonStyle())
      .rowGroup()
      Text("Sure runs these on your transactions. They are made and changed in Sure on the web.")
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
        .padding(.horizontal, 4)
    }
    NavigationLink {
      RuleRunsView(store: store)
    } label: {
      HStack {
        Text("Run history")
          .font(SureTheme.body)
          .foregroundStyle(SureTheme.text)
        Spacer(minLength: 8)
        DisclosureChevron()
      }
      .padding(.horizontal, 16)
      .frame(minHeight: 56)
      .contentShape(.rect)
    }
    .buttonStyle(RowButtonStyle())
    .rowGroup()
    .accessibilityHint("Shows each time a rule ran")
  }
}

extension EnvironmentValues {
  /// Nil while no Sure server is connected: rules live on Sure.
  @Entry var rulesStore: RulesStore? = nil
}
