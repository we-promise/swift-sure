import SwiftUI

/// One plan to choose from, as a pane of glass over the photo.
struct SubscriptionPlanRow: View {
  var plan: SubscriptionPlan
  var isSelected: Bool
  var select: () -> Void

  var body: some View {
    Button(action: select) {
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 3) {
          HStack(spacing: 8) {
            Text(plan.title)
              .font(SureTheme.bodyStrong)
            if let savings = plan.savingsPercent {
              Text("Save \(savings)%")
                .font(SureTheme.smallStrong)
                .foregroundStyle(SetupPalette.ink)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(SetupPalette.ink.opacity(0.16), in: Capsule())
            }
          }
          Text(SubscriptionCopy.detail(for: plan))
            .font(SureTheme.small)
            .foregroundStyle(SetupPalette.ink.opacity(0.7))
        }
        Spacer(minLength: 8)
        Text(plan.price)
          .font(SureTheme.bodyStrong.monospacedDigit())
      }
      .padding(.horizontal, 16)
      .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
      .background(
        SetupPalette.ink.opacity(isSelected ? 0.18 : 0.08),
        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
      )
      .overlay {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .strokeBorder(SetupPalette.ink.opacity(isSelected ? 0.9 : 0.18), lineWidth: isSelected ? 1.5 : 1)
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .accessibilityHint("Selects this subscription plan")
  }
}
