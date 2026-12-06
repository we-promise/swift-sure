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
          .tint(SetupPalette.ink)
          .font(SureTheme.body)
      } else if access.hasAccess {
        SubscriptionActiveView(access: access)
      } else {
        SubscriptionOfferView(access: access)
      }
    }
    .foregroundStyle(SetupPalette.ink)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .modifier(Backdrop(sky: sky))
  }

  /// The lake is a dark photo and keeps the screen dark; a sky follows the
  /// device's appearance.
  private struct Backdrop: ViewModifier {
    var sky: SureSky?

    func body(content: Content) -> some View {
      if let sky {
        content.background { SetupCanvas(sky: sky) }
      } else {
        content.lakeBackground(isDimmed: true)
      }
    }
  }
}
