import SwiftUI

/// The offer: one headline, what you get, the plans when there is a choice,
/// and a purchase button that stays at the bottom.
struct SubscriptionOfferView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  var access: SubscriptionAccessStore
  @State private var selectedID: String?
  @State private var risen = false

  private var selectedPlan: SubscriptionPlan? {
    access.plans.first { $0.id == selectedID } ?? access.plans.first
  }

  var body: some View {
    GeometryReader { proxy in
      ScrollView {
        VStack(alignment: .leading, spacing: 22) {
          VStack(alignment: .leading, spacing: 10) {
            Text("Connect your Sure server.")
              .font(SureTheme.font(34, .medium, relativeTo: .largeTitle))
              .tracking(-0.8)
              .shadow(color: .black.opacity(0.3), radius: 10, y: 2)
              .accessibilityAddTraits(.isHeader)
            Text("For people who run their own Sure server.")
              .font(SureTheme.body)
              .foregroundStyle(.white.opacity(0.78))
          }
          .fixedSize(horizontal: false, vertical: true)
          .firstRunRise(risen, delay: 0, reduceMotion: reduceMotion)

          benefits
            .firstRunRise(risen, delay: 0.06, reduceMotion: reduceMotion)

          if access.plans.count > 1 {
            VStack(spacing: 10) {
              ForEach(access.plans) { plan in
                SubscriptionPlanRow(plan: plan, isSelected: plan.id == selectedPlan?.id) {
                  selectedID = plan.id
                }
                .disabled(access.isBusy)
              }
            }
            .firstRunRise(risen, delay: 0.12, reduceMotion: reduceMotion)
          }
        }
        .frame(maxWidth: 560, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, 120)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .bottom)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
    .safeAreaInset(edge: .bottom, spacing: 0) { purchaseBar }
    .onAppear { risen = true }
  }

  private var benefits: some View {
    VStack(alignment: .leading, spacing: 12) {
      benefit("Accounts, budgets and insights")
      if selectedPlan?.familyShareable == true {
        benefit("Family Sharing included")
      }
      benefit("Apple Wallet stays free")
    }
  }

  private func benefit(_ text: LocalizedStringKey) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 12) {
      Image(systemName: "checkmark")
        .font(.system(size: 13, weight: .bold))
        .foregroundStyle(FirstRunPalette.bright)
        .accessibilityHidden(true)
      Text(text)
        .font(SureTheme.body)
        .fixedSize(horizontal: false, vertical: true)
    }
    .foregroundStyle(.white.opacity(0.92))
  }

  private var purchaseBar: some View {
    VStack(spacing: 10) {
      if let message = access.message {
        Label(message, systemImage: "exclamationmark.triangle.fill")
          .font(SureTheme.small)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(12)
          .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
      }
      if let plan = selectedPlan {
        Button {
          Task { await access.purchase(plan) }
        } label: {
          HStack(spacing: 8) {
            if access.isBusy { ProgressView().tint(FirstRunPalette.chartInk) }
            if let trial = plan.trialDuration {
              Text("Start \(trial) free")
            } else {
              Text("Subscribe")
            }
          }
          .font(SureTheme.bodyStrong)
          .frame(maxWidth: .infinity, minHeight: 56)
          .contentShape(.rect)
        }
        .buttonStyle(FirstRunBrandButtonStyle())
        .disabled(access.isBusy)
        Text(SubscriptionCopy.terms(for: plan))
          .font(SureTheme.small)
          .foregroundStyle(.white.opacity(0.7))
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
      } else {
        Text("Plans are unavailable right now.")
          .font(SureTheme.body)
        Button {
          Task { await access.refresh() }
        } label: {
          Text("Try again")
            .font(SureTheme.bodyStrong)
            .frame(maxWidth: .infinity, minHeight: 56)
            .contentShape(.rect)
        }
        .buttonStyle(FirstRunBrandButtonStyle())
        .disabled(access.isBusy)
      }
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 20) { smallPrint }
        VStack(spacing: 0) { smallPrint }
      }
      .font(SureTheme.smallStrong)
      .tint(.white.opacity(0.85))
    }
    .frame(maxWidth: 560)
    .padding(.horizontal, 24)
    .padding(.top, 12)
    .frame(maxWidth: .infinity)
    .background {
      LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
        .ignoresSafeArea()
    }
  }

  @ViewBuilder private var smallPrint: some View {
    Button("Restore purchases") {
      Task { await access.restore() }
    }
    .disabled(access.isBusy)
    .frame(minHeight: 44)
    Link("Terms of Use", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
      .frame(minHeight: 44)
    Link("Privacy Policy", destination: URL(string: "https://sure.am/privacy")!)
      .frame(minHeight: 44)
  }
}
