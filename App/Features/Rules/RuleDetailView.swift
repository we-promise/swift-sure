import SwiftUI

/// One rule: what it looks for, what it does, and each time it ran.
struct RuleDetailView: View {
  var store: RulesStore
  /// The rule as it was when the row was tapped.
  var opened: TransactionRule

  /// The store's copy, so a fresh read shows without leaving the screen.
  private var rule: TransactionRule { store.rule(opened.id) ?? opened }

  var body: some View {
    let names = store.names
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        VStack(alignment: .leading, spacing: 8) {
          if let name = rule.name {
            Text(name)
              .font(SureTheme.bodyStrong)
              .foregroundStyle(SureTheme.text)
          }
          Text(RuleWording.sentence(rule, names: names))
            .font(SureTheme.body)
            .foregroundStyle(SureTheme.text)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .accessibilityElement(children: .combine)

        parts("When", rule.conditions.map { RuleWording.condition($0, names: names) },
              none: "Every transaction")
        parts("Then", rule.actions.map { RuleWording.action($0, names: names) },
              none: "Nothing")

        VStack(spacing: 14) {
          FigureRow(label: "Status", value: rule.isActive ? String(localized: "On") : String(localized: "Off"), isAmount: false)
          if let date = rule.effectiveDate {
            RowRule()
            FigureRow(label: "Applies from", value: FinanceFormatters.fullDate(date), isAmount: false)
          }
        }
        .cardSurface()

        Text("Rules are made and changed in Sure on the web.")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .padding(.horizontal, 4)

        SectionHeading("Runs")
        RuleRunsList(store: store, scope: .rule(opened.id))
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle("Rule")
    #if os(iOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
    .task {
      await store.refresh(opened.id)
      await store.loadRuns(.rule(opened.id))
    }
    .refreshable {
      await store.refresh(opened.id)
      await store.loadRuns(.rule(opened.id))
    }
  }

  /// The tests or the actions, one to a line.
  private func parts(_ title: LocalizedStringKey, _ lines: [String], none: LocalizedStringKey) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      SectionHeading(title)
      VStack(alignment: .leading, spacing: 10) {
        if lines.isEmpty {
          Text(none)
        } else {
          ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
            Text(Self.capitalized(line))
              .fixedSize(horizontal: false, vertical: true)
          }
        }
      }
      .font(SureTheme.body)
      .foregroundStyle(SureTheme.text)
      .frame(maxWidth: .infinity, alignment: .leading)
      .cardSurface()
    }
  }

  /// A line of its own starts with a capital; the same words mid-sentence do not.
  private static func capitalized(_ line: String) -> String {
    line.prefix(1).uppercased() + line.dropFirst()
  }
}
