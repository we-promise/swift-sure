import SwiftUI

/// The subscription screen: the offer, or what is active. Drawn over first
/// run's lake so buying a server looks like the rest of getting started.
struct SubscriptionAccessView: View {
  var access: SubscriptionAccessStore
  /// Inside setup the lake gives way to a sky; elsewhere it stays.
  var sky: SureSky? = nil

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
    .background { if let sky { SetupCanvas(sky: sky) } }
    .lakeBackground(isDimmed: true)
  }
}
