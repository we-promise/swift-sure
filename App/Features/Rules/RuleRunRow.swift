import SwiftUI

/// One run of a rule: when, what set it off and what it changed.
struct RuleRunRow: View {
  var run: TransactionRuleRun
  /// Shown where runs of several rules are listed together.
  var ruleTitle: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      if let ruleTitle {
        Text(ruleTitle)
          .font(SureTheme.body)
          .foregroundStyle(SureTheme.text)
          .lineLimit(2)
      }
      Text(RuleRunWording.summary(run))
        .font(ruleTitle == nil ? SureTheme.body : SureTheme.small)
        .foregroundStyle(summaryColor)
        .fixedSize(horizontal: false, vertical: true)
      Text(RuleRunWording.occasion(run))
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .frame(minHeight: 56)
    .accessibilityElement(children: .combine)
  }

  private var summaryColor: Color {
    if run.outcome == .failed { return SureTheme.negative }
    return ruleTitle == nil ? SureTheme.text : SureTheme.muted
  }
}
