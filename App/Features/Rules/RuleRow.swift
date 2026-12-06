import SwiftUI

/// One rule in the list: what it is called, what it does, and whether it is off.
struct RuleRow: View {
  var rule: TransactionRule
  var names: [UUID: String]

  var body: some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 2) {
        Text(RuleWording.title(rule, names: names))
          .font(SureTheme.body)
          .foregroundStyle(SureTheme.text)
          .lineLimit(rule.name == nil ? 3 : 1)
          .multilineTextAlignment(.leading)
        if rule.name != nil {
          Text(RuleWording.sentence(rule, names: names))
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .lineLimit(3)
            .multilineTextAlignment(.leading)
        }
      }
      Spacer(minLength: 8)
      if !rule.isActive {
        Text("Off")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
      }
      DisclosureChevron()
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .frame(minHeight: 56)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }
}
