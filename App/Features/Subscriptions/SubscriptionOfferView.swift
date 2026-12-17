import SwiftUI

/// The plan choice and purchase stay together at the bottom when there is room.
struct SubscriptionOfferView: View {
  var access: SubscriptionAccessStore
  @State private var selectedID: String?

  private var selectedPlan: SubscriptionPlan? {
    access.plans.first { $0.id == selectedID } ?? access.plans.first
  }

  var body: some View {
    GeometryReader { proxy in
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          Text("Connect your server")
            .font(SureTheme.font(32, .medium, relativeTo: .largeTitle))
            .tracking(-0.8)
            .accessibilityAddTraits(.isHeader)
          Text("Your contribution keeps Sure free and open source. Hosting is not included.")
            .font(SureTheme.body)
            .foregroundStyle(SetupPalette.ink.opacity(0.78))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 12)
          if access.plans.count > 1 {
            ViewThatFits(in: .horizontal) {
              HStack(spacing: 4) { planButtons }
              VStack(spacing: 4) { planButtons }
            }
            .padding(4)
            .background(SetupPalette.control, in: RoundedRectangle(cornerRadius: 16))
            .padding(.top, 34)
          }
          purchaseBar.padding(.top, 16)
        }
        .frame(maxWidth: 520, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, 72)
        .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .bottom)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
  }

  private var planButtons: some View {
    ForEach(access.plans) { plan in
      SubscriptionPlanRow(plan: plan, isSelected: plan.id == selectedPlan?.id) {
        selectedID = plan.id
      }
      .disabled(access.isBusy)
    }
  }

  private var purchaseBar: some View {
    VStack(spacing: 10) {
      if let message = access.message {
        Label(message, systemImage: "exclamationmark.triangle.fill")
          .font(SureTheme.small)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(12)
          .background(SetupPalette.ground.opacity(0.7), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
          .foregroundStyle(SetupPalette.ink.opacity(0.7))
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
        HStack(spacing: 24) { smallPrint }
        VStack(spacing: 0) { smallPrint }
      }
      .font(SureTheme.small)
      .tint(SetupPalette.ink.opacity(0.7))
    }
    .frame(maxWidth: .infinity)
    .padding(.bottom, 12)
  }

  @ViewBuilder private var smallPrint: some View {
    Button("Restore purchases") {
      Task { await access.restore() }
    }
    .disabled(access.isBusy)
    .frame(minHeight: 44)
    Link("Terms", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
      .frame(minHeight: 44)
    Link("Privacy", destination: URL(string: "https://sure.am/privacy")!)
      .frame(minHeight: 44)
  }
}
