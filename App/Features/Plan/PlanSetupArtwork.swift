import SwiftUI

/// A tilted, glossy sample budget, the Plan tab's version of first run's
/// chart cards. The figures are an illustration, never the person's records:
/// VoiceOver hears one label for the whole stage.
struct PlanSetupArtwork: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  /// Room the stage may take; the cards shrink to fit it.
  var height: CGFloat = 330
  @State private var entered = false
  @State private var floating = false
  @State private var drawn = false

  private struct Line: Identifiable {
    var name: String
    var spent: Decimal
    var limit: Decimal
    var tint: FirstRunShowcase.Tint
    var id: String { name }
  }

  private static let currency = CurrencyCode("USD")!
  private static let lines = [
    Line(name: String(localized: "Groceries"), spent: 486, limit: 600, tint: .food),
    Line(name: String(localized: "Shopping"), spent: 342, limit: 400, tint: .shopping),
    Line(name: String(localized: "Transport"), spent: 171, limit: 300, tint: .transport)
  ]
  private static let budget: Decimal = 2_000
  private static let spent: Decimal = 1_386
  private static let canvas = CGSize(width: 402, height: 330)

  var body: some View {
    GeometryReader { proxy in
      let scale = min(proxy.size.width / Self.canvas.width, height / Self.canvas.height, 1.4)
      ZStack {
        RadialGradient(
          colors: [Color(red: 0.65, green: 0.96, blue: 0.77).opacity(0.9), .clear],
          center: UnitPoint(x: 0.55, y: 0.5),
          startRadius: 0,
          endRadius: 220
        )
        .scaleEffect(x: 1.3, y: 1)
        .padding(-40)
        cards
          .rotation3DEffect(.degrees(entered ? 5 : -2), axis: (x: 0, y: 0, z: 1))
          .rotation3DEffect(.degrees(entered ? -16 : -2), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
          .rotation3DEffect(.degrees(entered ? 22 : 50), axis: (x: 1, y: 0, z: 0), anchor: UnitPoint(x: 0.5, y: 0.75), perspective: 0.4)
          .scaleEffect(entered ? 1 : 0.85)
          .offset(y: entered ? 0 : 60)
          .opacity(entered ? 1 : 0)
          .rotationEffect(.degrees(floating ? -1 : 0))
          .offset(y: floating ? -6 : 0)
      }
      .frame(width: Self.canvas.width, height: Self.canvas.height)
      .scaleEffect(scale, anchor: .top)
      .frame(width: proxy.size.width, height: height, alignment: .top)
    }
    .frame(height: height)
    .allowsHitTesting(false)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Illustration of a monthly budget with three categories")
    .onAppear(perform: animateIn)
  }

  private func animateIn() {
    guard !reduceMotion else {
      entered = true
      drawn = true
      return
    }
    withAnimation(.spring(duration: 1.7, bounce: 0)) { entered = true }
    withAnimation(.easeOut(duration: 1.6).delay(0.35)) { drawn = true }
    withAnimation(.easeInOut(duration: 3.5).repeatForever(autoreverses: true).delay(1.7)) { floating = true }
  }

  private var cards: some View {
    ZStack(alignment: .topLeading) {
      FirstRunGlossCard {
        VStack(alignment: .leading, spacing: 10) {
          HStack(alignment: .firstTextBaseline) {
            Text("\(Date.now.formatted(.dateTime.month(.wide))) budget")
              .font(.system(size: 12, weight: .medium))
            Spacer()
            Text("of \(money(Self.budget))")
              .font(.system(size: 10))
              .foregroundStyle(FirstRunPalette.chartLabel)
          }
          Text("\(money(Self.budget - Self.spent)) left")
            .font(.system(size: 22, weight: .medium).monospacedDigit())
            .tracking(-0.5)
          bar(share: Self.share(Self.spent, of: Self.budget), tint: FirstRunPalette.green, height: 7)
            .padding(.bottom, 4)
          ForEach(Self.lines) { line in
            VStack(spacing: 4) {
              HStack(spacing: 6) {
                Circle().fill(FirstRunPalette.color(line.tint)).frame(width: 7, height: 7)
                Text(line.name)
                Spacer(minLength: 0)
                Text("\(money(line.spent)) of \(money(line.limit))").monospacedDigit()
              }
              .font(.system(size: 12, weight: .medium))
              bar(share: Self.share(line.spent, of: line.limit), tint: FirstRunPalette.color(line.tint), height: 5)
            }
          }
        }
      }
      .frame(width: 290)
      .offset(x: 56, y: 12)

      FirstRunGlossCard(cornerRadius: 19, padding: 0, sheenDelay: 0.9) {
        Label("On track", systemImage: "checkmark")
          .font(.system(size: 13, weight: .medium))
          .foregroundStyle(FirstRunPalette.greenDark)
          .padding(.horizontal, 14)
          .frame(height: 38)
          .fixedSize()
      }
      .offset(x: 22, y: 232)
    }
    .foregroundStyle(FirstRunPalette.chartInk)
    .frame(width: Self.canvas.width, height: Self.canvas.height, alignment: .topLeading)
  }

  private func bar(share: Double, tint: Color, height: CGFloat) -> some View {
    Capsule()
      .fill(tint.opacity(0.14))
      .overlay(alignment: .leading) {
        Rectangle()
          .fill(tint)
          .scaleEffect(x: share * (drawn ? 1 : 0), anchor: .leading)
      }
      .clipShape(Capsule())
      .frame(height: height)
  }

  private func money(_ amount: Decimal) -> String {
    FinanceFormatters.wholeCurrency(DecimalMoney(amount: amount, currency: Self.currency))
  }

  // Floating point is used only for bar geometry.
  private static func share(_ amount: Decimal, of limit: Decimal) -> Double {
    guard limit > 0 else { return 0 }
    return min(NSDecimalNumber(decimal: amount / limit).doubleValue, 1)
  }
}
