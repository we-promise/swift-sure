import SwiftUI

struct InsightRow: View {
  var insight: BackendInsight
  var isAcknowledging: Bool
  var acknowledge: () -> Void

  @Environment(\.layoutDirection) private var layoutDirection
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var dragOffset: CGFloat = 0
  @State private var cellWidth: CGFloat = 0
  @State private var hasTriggeredDismissal = false

  var body: some View {
    ZStack(alignment: .trailing) {
      Text("Dismiss")
        .font(SureTheme.smallStrong)
        .foregroundStyle(SureTheme.muted)
        .padding(.horizontal, 12)
        .opacity(dragOffset == 0 ? 0 : 1)
        .accessibilityHidden(true)
      HStack(alignment: .top) {
        content
        Spacer(minLength: 0)
        if isAcknowledging {
          ProgressView()
            .controlSize(.small)
            .accessibilityLabel("Dismissing insight")
        }
        #if os(macOS)
        Button("Dismiss", action: acknowledge)
          .buttonStyle(PillButtonStyle())
          .disabled(isAcknowledging)
        #endif
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(SureTheme.surface)
      .offset(x: dragOffset)
    }
    .clipped()
    .contentShape(Rectangle())
    .excludingTabSwipes()
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { cellWidth = $0 }
    .simultaneousGesture(
      DragGesture(minimumDistance: 24)
        .onChanged { value in
          guard !isAcknowledging, !hasTriggeredDismissal, cellWidth > 0,
                abs(value.translation.width) > abs(value.translation.height) * 1.5 else { return }
          let direction: CGFloat = layoutDirection == .rightToLeft ? 1 : -1
          let distance = max(0, value.translation.width * direction)
          dragOffset = direction * min(cellWidth, distance)
          if distance >= cellWidth / 3 {
            hasTriggeredDismissal = true
            acknowledge()
          }
        }
        .onEnded { _ in
          withAnimation(reduceMotion ? nil : .snappy) { dragOffset = 0 }
          hasTriggeredDismissal = false
        }
    )
    .contextMenu {
      Button("Dismiss insight", action: acknowledge).disabled(isAcknowledging)
    }
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("insight-" + insight.id)
    .accessibilityHint("Swipe to dismiss this insight")
    .accessibilityAction(named: Text("Dismiss insight")) {
      if !isAcknowledging { acknowledge() }
    }
  }

  private var content: some View {
    HStack(alignment: .top, spacing: 12) {
      let tint = tint(for: insight.type)
      Image(systemName: symbol(for: insight.type))
        .font(SureTheme.glyph)
        .foregroundStyle(tint.ink)
        .frame(width: 40, height: 40)
        .background(tint.background, in: .rect(cornerRadius: SureTheme.tileRadius))
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 4) {
        Text(insight.title)
          .font(SureTheme.bodyStrong)
          .foregroundStyle(SureTheme.text)
        Text(insight.body)
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
      }
      .fixedSize(horizontal: false, vertical: true)
    }
  }

  private func symbol(for type: String) -> String {
    switch type {
    case "savings_rate_change": "banknote.fill"
    case "spending_anomaly": "waveform.path.ecg"
    case "cash_flow_warning", "budget_at_risk": "exclamationmark.triangle.fill"
    case "net_worth_milestone": "trophy.fill"
    case "subscription_audit": "arrow.trianglehead.2.clockwise.rotate.90"
    case "idle_cash": "wallet.bifold.fill"
    case "budget_on_track": "checkmark.circle.fill"
    default: "lightbulb.fill"
    }
  }

  /// Green for good news, amber for what needs care, blue for the rest.
  private func tint(for type: String) -> Tint {
    switch type {
    case "savings_rate_change", "net_worth_milestone", "budget_on_track": Tint(hue: 130)
    case "spending_anomaly", "cash_flow_warning", "budget_at_risk": Tint(hue: 35)
    default: Tint(hue: 205)
    }
  }
}
