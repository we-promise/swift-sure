import SwiftUI

struct SubscriptionPlanRow: View {
  var plan: SubscriptionPlan
  var isSelected: Bool
  var select: () -> Void

  var body: some View {
    Button(action: select) {
      HStack(spacing: 6) {
        Text(plan.title)
        Text(plan.price)
      }
      .font(SureTheme.smallStrong)
      .fixedSize(horizontal: false, vertical: true)
      .padding(.horizontal, 8)
      .foregroundStyle(isSelected ? SetupPalette.onInk : SetupPalette.ink)
      .frame(maxWidth: .infinity, minHeight: 46)
      .background(isSelected ? SetupPalette.ink : Color.clear, in: RoundedRectangle(cornerRadius: 12))
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text("\(plan.title), \(plan.price)"))
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}
