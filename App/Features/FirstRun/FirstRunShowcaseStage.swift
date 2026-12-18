import SwiftUI

/// Floating, tilted stack of glossy chart cards behind the intro. Laid out on
/// the design's 402 × 400 pt canvas and scaled to fit above the copy.
struct FirstRunShowcaseStage: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  var showcase: FirstRunShowcase
  var configuration: FirstRunConfiguration

  @State private var entered = false
  @State private var floating = false
  @State private var drawn = false
  @State private var visibleRows = 0

  enum Reveal: Equatable {
    case card, curve, categories(Int)

    static func steps(count: Int, reduceMotion: Bool) -> [(wait: Duration, reveal: Reveal)] {
      guard !reduceMotion else { return [] }
      return [(.milliseconds(450), .card), (.milliseconds(300), .curve)]
        + (0..<count).map { (.milliseconds($0 == 0 ? 450 : 200), .categories($0 + 1)) }
    }
  }

  static let canvas = CGSize(width: 402, height: 400)
  // The tilt leaves space above and below the cards on the design canvas.
  // Fit the visible stack, including its drift, without changing the rotation anchors.
  private static let visibleHeight: CGFloat = 312

  var body: some View {
    GeometryReader { proxy in
      // Reserve sky on short displays and share spare height above and below the stack.
      let inset = min(36, proxy.size.height * 0.12)
      let scale = min(proxy.size.width / Self.canvas.width, (proxy.size.height - inset) / Self.visibleHeight, 1.4)
      ZStack {
        RadialGradient(
          colors: [Color(red: 0.65, green: 0.96, blue: 0.77).opacity(0.9), .clear],
          center: UnitPoint(x: 0.55, y: 0.5),
          startRadius: 0,
          endRadius: 220
        )
        .scaleEffect(x: 1.3, y: 1)
        .padding(-40)
        Ellipse()
          .fill(FirstRunPalette.glow.opacity(0.22))
          .frame(width: 290, height: 36)
          .blur(radius: 22)
          .offset(x: 16, y: 142)
        cards
          .rotation3DEffect(.degrees(entered ? 5 : -2), axis: (x: 0, y: 0, z: 1))
          .rotation3DEffect(.degrees(entered ? -16 : -2), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
          .rotation3DEffect(.degrees(entered ? 22 : 50), axis: (x: 1, y: 0, z: 0), anchor: UnitPoint(x: 0.5, y: 0.75), perspective: 0.4)
          .scaleEffect(entered ? 1 : 0.85)
          .offset(y: entered ? 0 : 60)
          .rotationEffect(.degrees(floating ? -1 : 0))
          .offset(y: floating ? -6 : 0)
      }
      .frame(width: Self.canvas.width, height: Self.canvas.height)
      .scaleEffect(scale)
      .frame(height: Self.visibleHeight * scale)
      .opacity(entered ? 1 : 0)
      .accessibilityHidden(true)
      // Keep VoiceOver focus on the cards, excluding the oversized glow.
      .overlay {
        Color.clear
          .frame(width: Self.canvas.width * scale)
          .accessibilityElement()
          .accessibilityLabel(Text(String(localized: "first_run.accessibility.artwork", table: "FirstRun")))
          .accessibilityHidden(!entered)
      }
      .padding(.top, inset)
      .frame(width: proxy.size.width, height: proxy.size.height)
    }
    .dynamicTypeSize(.large)
    .allowsHitTesting(false)
    .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: entered) { _, shown in
      shown && !reduceMotion
    }
    .sensoryFeedback(.impact(weight: .light, intensity: 0.35), trigger: visibleRows) { old, new in
      new > old && !reduceMotion
    }
    .task(id: reduceMotion) { await animateIn() }
  }

  private func animateIn() async {
    let steps = Reveal.steps(count: showcase.categories.count, reduceMotion: reduceMotion)
    guard !steps.isEmpty, !entered else {
      entered = true
      drawn = true
      visibleRows = showcase.categories.count
      floating = false
      return
    }
    for step in steps {
      do { try await Task.sleep(for: step.wait) } catch { return }
      switch step.reveal {
      case .card:
        withAnimation(.spring(duration: 0.65, bounce: 0.12)) { entered = true }
      case .curve:
        withAnimation(.easeOut(duration: 0.6)) { drawn = true }
      case .categories(let count):
        withAnimation(.spring(duration: 0.4, bounce: 0.12)) { visibleRows = count }
      }
    }
    withAnimation(.easeInOut(duration: 3.5).repeatForever(autoreverses: true)) { floating = true }
  }

  private var cards: some View {
    ZStack(alignment: .topLeading) {
      FirstRunGlossCard {
        VStack(alignment: .leading, spacing: 2) {
          header(Text(String(format: String(localized: "first_run.showcase.month_spending", table: "FirstRun"),
            locale: .current, configuration.currentMonth)),
            trailing: Text(String(format: String(localized: "first_run.showcase.days", table: "FirstRun"),
              locale: .current, showcase.curve.elapsedDays)))
          Text(FinanceFormatters.currency(DecimalMoney(amount: showcase.curve.currentTotal, currency: showcase.currency)))
            .font(.system(size: 22, weight: .medium).monospacedDigit())
            .tracking(-0.5)
            .padding(.bottom, 8)
          FirstRunCurveChart(curve: showcase.curve, currency: showcase.currency, progress: drawn ? 1 : 0)
            .frame(height: 150)
        }
      }
      .frame(width: 290)
      .offset(x: 52, y: 8)

      FirstRunGlossCard(sheenDelay: 0.6) {
        VStack(alignment: .leading, spacing: 7) {
          Text(String(localized: "first_run.showcase.where_it_went", table: "FirstRun"))
            .font(.system(size: 11))
            .foregroundStyle(FirstRunPalette.chartLabel)
          ForEach(Array(showcase.categories.enumerated()), id: \.element.id) { index, category in
            categoryBar(category, visible: index < visibleRows)
          }
        }
      }
      .frame(width: 200)
      .scaleEffect(visibleRows > 0 ? 1.04 : 0.9)
      .opacity(visibleRows > 0 ? 1 : 0)
      .offset(x: 18, y: 204)

      // Sits on the chart's empty lower corner, clear of the category amounts.
      deltaPill(showcase.curve.delta)
        .opacity(drawn ? 1 : 0)
        .offset(x: 186, y: 168)
    }
    .foregroundStyle(FirstRunPalette.chartInk)
    .frame(width: Self.canvas.width, height: Self.canvas.height, alignment: .topLeading)
  }

  private func categoryBar(_ category: FirstRunShowcase.Category, visible: Bool) -> some View {
    let tint = FirstRunPalette.color(category.tint)
    return VStack(spacing: 4) {
      HStack(spacing: 6) {
        Circle().fill(tint).frame(width: 7, height: 7)
        Text(category.name)
        Spacer(minLength: 0)
        Text(money(category.amount)).monospacedDigit()
      }
      .font(.system(size: 12, weight: .medium))
      Capsule()
        .fill(tint.opacity(0.14))
        .overlay(alignment: .leading) {
          Rectangle()
            .fill(tint)
            .scaleEffect(x: showcase.share(of: category) * (visible ? 1 : 0), anchor: .leading)
        }
        .clipShape(Capsule())
        .frame(height: 5)
    }
    .opacity(visible ? 1 : 0)
  }

  private func header(_ title: Text, trailing: Text) -> some View {
    HStack(alignment: .firstTextBaseline) {
      title.font(.system(size: 12, weight: .medium))
      Spacer()
      trailing.font(.system(size: 10)).foregroundStyle(FirstRunPalette.chartLabel)
    }
  }

  private func deltaPill(_ delta: Decimal) -> some View {
    FirstRunGlossCard(cornerRadius: 19, padding: 0, sheenDelay: 1.2) {
      Label {
        Text(deltaLabel(delta))
      } icon: {
        Image(systemName: delta >= 0 ? "arrow.down" : "arrow.up")
      }
      .font(.system(size: 13, weight: .medium))
      .foregroundStyle(delta >= 0 ? FirstRunPalette.greenDark : Color.red)
      .padding(.horizontal, 14)
      .frame(height: 38)
      .fixedSize()
    }
  }

  private func money(_ amount: Decimal) -> String {
    FinanceFormatters.wholeCurrency(DecimalMoney(amount: amount, currency: showcase.currency))
  }

  private func deltaLabel(_ delta: Decimal) -> String {
    let key: String.LocalizationValue = delta >= 0 ? "first_run.showcase.less_than" : "first_run.showcase.more_than"
    return String(format: String(localized: key, table: "FirstRun"),
      locale: .current, money(abs(delta)), configuration.previousMonth)
  }
}
