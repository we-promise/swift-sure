import SwiftUI

/// The runs in one scope, in whichever state they are.
struct RuleRunsList: View {
  var store: RulesStore
  var scope: RulesStore.RunsScope

  var body: some View {
    switch store.runs[scope] ?? .loading {
    case .loading:
      LoadingLines(count: 3, label: "Loading runs…", style: .rows)
        .cardSurface()
    case .failed(let message):
      Notice(message, retry: { await store.loadRuns(scope) })
    case .loaded(let runs) where runs.isEmpty:
      (scope == .all ? Text("No rule has run yet.") : Text("This rule has not run yet."))
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    case .loaded(let runs):
      VStack(spacing: 0) {
        ForEach(Array(runs.enumerated()), id: \.element.id) { index, run in
          if index > 0 { RowRule(inset: .text) }
          RuleRunRow(run: run, ruleTitle: scope == .all ? title(run) : nil)
        }
      }
      .rowGroup()
    }
  }

  /// The rule as it is called now, or as it was called when it ran. A rule
  /// that has since been deleted and never had a name is said to be so.
  private func title(_ run: TransactionRuleRun) -> String {
    if let rule = store.rule(run.ruleID) { return RuleWording.title(rule, names: store.names) }
    return run.ruleName ?? String(localized: "A rule that is no longer here")
  }
}
