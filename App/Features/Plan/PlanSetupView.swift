import SwiftUI

/// Plan with no Sure server: what the tab does once one is connected, and the
/// way to connect it. Drawn like first run, over the same lake.
struct PlanSetupView: View {
  @Environment(\.showSignIn) private var showSignIn
  @Environment(\.showDemoSignIn) private var showDemoSignIn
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
          // The copy below needs about 390 points; the cards take what is left.
          PlanSetupArtwork(height: min(max(proxy.size.height - 390, 190), 440))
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
      Text("Know what’s left before you spend it.")
        .font(SureTheme.font(32, .medium, relativeTo: .largeTitle))
        .tracking(-0.8)
        .shadow(color: .black.opacity(0.3), radius: 10, y: 2)
        .fixedSize(horizontal: false, vertical: true)
        .firstRunRise(risen, delay: 0, reduceMotion: reduceMotion)

      Text("Budgets come from a Sure server. Connect yours and this tab tracks every category through the month.")
        .font(SureTheme.body)
        .foregroundStyle(.white.opacity(0.78))
        .fixedSize(horizontal: false, vertical: true)
        .padding(.bottom, 10)
        .firstRunRise(risen, delay: 0.06, reduceMotion: reduceMotion)

      VStack(spacing: 4) {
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

        Button("Look around the demo first", action: showDemoSignIn)
          .buttonStyle(.plain)
          .font(SureTheme.smallStrong)
          .frame(maxWidth: .infinity, minHeight: 44)
          .contentShape(.rect)
          .accessibilityHint("Opens sign-in for Sure’s demo. It is free.")

        Text(Self.priceLine(for: offer))
          .font(SureTheme.small)
          .foregroundStyle(.white.opacity(0.65))
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
      }
      .frame(maxWidth: .infinity)
      .firstRunRise(risen, delay: 0.12, reduceMotion: reduceMotion)
    }
    .frame(maxWidth: 520, alignment: .leading)
    .frame(maxWidth: .infinity)
    .padding(.horizontal, 24)
    .padding(.bottom, 12)
  }

  /// What a Sure server costs this person, from the App Store's own figures.
  static func priceLine(for offer: FirstRunServerOffer) -> String {
    switch offer {
    case .included:
      String(localized: "Your subscription covers it.")
    case .subscription(let price, let trial?):
      String(localized: "\(trial) free, then \(price) a month. Apple Wallet stays free.")
    case .subscription(let price, nil):
      String(localized: "\(price) a month. Apple Wallet stays free.")
    case .unknown:
      String(localized: "Needs a subscription. Apple Wallet stays free.")
    }
  }
}
