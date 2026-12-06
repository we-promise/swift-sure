import SwiftUI

/// What a subscriber sees: that it is on, when it ends if they cancelled,
/// and the way to manage it.
struct SubscriptionActiveView: View {
  var access: SubscriptionAccessStore

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Spacer(minLength: 0)
      Image(systemName: "checkmark")
        .font(.system(size: 22, weight: .bold))
        .foregroundStyle(FirstRunPalette.chartInk)
        .frame(width: 52, height: 52)
        .background(FirstRunPalette.bright, in: Circle())
        .accessibilityHidden(true)
      Text("You’re subscribed.")
        .font(SureTheme.font(34, .medium, relativeTo: .largeTitle))
        .tracking(-0.8)
        .shadow(color: SetupPalette.ground.opacity(0.4), radius: 10, y: 2)
        .accessibilityAddTraits(.isHeader)
      Group {
        if access.renewalCancelled, let end = access.accessEnd {
          Text("Sync stops on \(end.formatted(date: .abbreviated, time: .shortened)). Apple Wallet, your downloaded data and the assistant stay.")
        } else {
          Text("Sync with your Sure server is on.")
        }
      }
      .font(SureTheme.body)
      .foregroundStyle(SetupPalette.ink.opacity(0.78))
      .fixedSize(horizontal: false, vertical: true)
      .padding(.bottom, 10)

      Link(destination: URL(string: "https://apps.apple.com/account/subscriptions")!) {
        Text("Manage subscription")
          .font(SureTheme.bodyStrong)
          .frame(maxWidth: .infinity, minHeight: 56)
          .foregroundStyle(FirstRunPalette.chartInk)
          .background(FirstRunPalette.bright, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
      }
    }
    .frame(maxWidth: 560, alignment: .leading)
    .padding(.horizontal, 24)
    .padding(.bottom, 24)
    .frame(maxWidth: .infinity)
  }
}
