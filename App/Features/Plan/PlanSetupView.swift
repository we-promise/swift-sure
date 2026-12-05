import SwiftUI

/// Plan with no Sure server: what the tab does once one is connected, and the
/// way to connect it. Drawn like first run, over the same lake.
struct PlanSetupView: View {
  @Environment(\.showSignIn) private var showSignIn
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  /// True when a subscription is active and only sign-in is missing.
  var hasSyncAccess: Bool
  var offer: FirstRunServerOffer

  @State private var risen = false

  var body: some View {
    GeometryReader { proxy in
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          Text("Plan")
            .font(SureTheme.title)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, SureTheme.margin)
          // The copy below needs about 250 points; the card takes what is left.
          PlanSetupArtwork(height: min(max(proxy.size.height - 250, 190), 440))
          Spacer(minLength: 12)
          text
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .topLeading)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
    .background {
      GeometryReader { proxy in
        FirstRunBackdrop()
          .frame(width: proxy.size.width, height: proxy.size.height)
          .clipped()
      }
      .ignoresSafeArea()
    }
    .background(FirstRunPalette.night)
    .environment(\.colorScheme, .dark)
    .titleInPage()
    #if os(iOS)
    .toolbarColorScheme(.dark, for: .navigationBar, .tabBar)
    #endif
    .onAppear { risen = true }
  }

  private var text: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Know what’s left to spend.")
        .font(SureTheme.font(32, .medium, relativeTo: .largeTitle))
        .tracking(-0.8)
        .shadow(color: .black.opacity(0.3), radius: 10, y: 2)
        .fixedSize(horizontal: false, vertical: true)
        .firstRunRise(risen, delay: 0, reduceMotion: reduceMotion)

      VStack(spacing: 12) {
        Button(action: showSignIn) {
          HStack(spacing: 8) {
            Text(hasSyncAccess ? "Connect my Sure server" : "Set up my Sure server")
            Image(systemName: "arrow.right")
          }
          .font(SureTheme.bodyStrong)
          .frame(maxWidth: .infinity, minHeight: 56)
          .contentShape(.rect)
        }
        .buttonStyle(FirstRunPrimaryButtonStyle())
        .accessibilityHint(hasSyncAccess ? "Opens Sure sign-in" : "Shows subscription options")

        Text(Self.priceLine(for: offer))
          .font(SureTheme.small)
          .foregroundStyle(.white.opacity(0.65))
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
      }
      .frame(maxWidth: .infinity)
      .firstRunRise(risen, delay: 0.06, reduceMotion: reduceMotion)
    }
    .frame(maxWidth: 520, alignment: .leading)
    .frame(maxWidth: .infinity)
    .padding(.horizontal, 24)
    .padding(.bottom, 20)
  }

  /// What a Sure server costs this person, from the App Store's own figures.
  static func priceLine(for offer: FirstRunServerOffer) -> String {
    switch offer {
    case .included:
      String(localized: "Your subscription covers it.")
    case .subscription(let price, let trial?):
      String(localized: "\(trial) free, then \(price) a month.")
    case .subscription(let price, nil):
      String(localized: "\(price) a month.")
    case .unknown:
      String(localized: "Needs a subscription.")
    }
  }
}
