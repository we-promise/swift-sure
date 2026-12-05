import SwiftUI

/// The subscription screen: the offer, or what is active. Drawn over first
/// run's lake so buying a server looks like the rest of getting started.
struct SubscriptionAccessView: View {
  var access: SubscriptionAccessStore

  var body: some View {
    Group {
      if access.isChecking {
        ProgressView("Checking subscription…")
          .tint(.white)
          .font(SureTheme.body)
      } else if access.hasAccess {
        SubscriptionActiveView(access: access)
      } else {
        SubscriptionOfferView(access: access)
      }
    }
    .foregroundStyle(.white)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .lakeBackground(isDimmed: true)
  }
}
