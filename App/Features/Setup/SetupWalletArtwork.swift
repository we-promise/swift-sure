import SwiftUI

/// The three things Wallet shares, stacked as Wallet stacks them so each
/// name shows: Savings, Apple Cash and Apple Card. Drawn here to look like
/// the cards in Wallet; Apple's own card art and logo are not ours to ship.
///
/// The cards start as one pile and deal upward one after another, a light
/// passes over the front card, and then they drift a little. Under Reduce
/// Motion they are simply there.
struct SetupWalletArtwork: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  /// How many cards have left the pile, back card first.
  @State private var dealt = 0
  @State private var drifts = false
  @State private var shines = false

  var body: some View {
    ZStack {
      card("Savings") {
        LinearGradient(
          colors: [Color(red: 0.16, green: 0.42, blue: 0.3), Color(red: 0.05, green: 0.2, blue: 0.14)],
          startPoint: .topLeading, endPoint: .bottomTrailing
        )
      }
      .foregroundStyle(.white)
      .modifier(Dealt(isOut: dealt > 0, scale: 0.88, y: -56, drift: drifts ? -5 : 0, tilt: drifts ? -1.5 : 0))

      card("Apple Cash") {
        ZStack {
          Color(white: 0.07)
          CashDots()
        }
      }
      .foregroundStyle(.white)
      .modifier(Dealt(isOut: dealt > 1, scale: 0.94, y: -22, drift: drifts ? -2 : 0, tilt: drifts ? 1 : 0))

      card("Apple Card") {
        ZStack {
          Color(white: 0.97)
          SpendingGlow()
            .rotationEffect(.degrees(drifts ? 8 : -8))
            .scaleEffect(1.25)
          shine
        }
      }
      .foregroundStyle(Color(white: 0.2))
      .modifier(Dealt(isOut: dealt > 2, scale: 1, y: 18, drift: drifts ? 3 : 0, tilt: 0))
    }
    .frame(height: 210)
    .accessibilityHidden(true)
    .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: dealt) { _, dealt in dealt > 0 && !reduceMotion }
    .task { await play() }
  }

  /// A band of light that crosses the front card once it has landed.
  private var shine: some View {
    LinearGradient(
      colors: [.clear, .white.opacity(0.75), .clear],
      startPoint: .leading, endPoint: .trailing
    )
    .frame(width: 90)
    .rotationEffect(.degrees(20))
    .offset(x: shines ? 230 : -230)
    .blendMode(.plusLighter)
  }

  private func play() async {
    guard !reduceMotion else {
      dealt = 3
      return
    }
    try? await Task.sleep(for: .seconds(0.35))
    for count in 1...3 {
      withAnimation(.spring(duration: 0.55, bounce: 0.3)) { dealt = count }
      try? await Task.sleep(for: .seconds(0.16))
    }
    try? await Task.sleep(for: .seconds(0.3))
    withAnimation(.easeInOut(duration: 0.9)) { shines = true }
    withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) { drifts = true }
  }

  private func card(_ name: String, @ViewBuilder face: () -> some View) -> some View {
    face()
      .frame(width: 230, height: 144)
      .overlay(alignment: .topLeading) {
        Text(verbatim: name)
          .font(.system(size: 13, weight: .semibold))
          .padding(14)
      }
      .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color(white: 0.5).opacity(0.25))
      }
      .shadow(color: .black.opacity(0.22), radius: 12, y: -2)
  }
}

/// The soft colours that pool on an Apple Card as it is spent on.
private struct SpendingGlow: View {
  var body: some View {
    ZStack {
      blob(Color(red: 1, green: 0.62, blue: 0.2), x: 170, y: 110, size: 130)
      blob(Color(red: 1, green: 0.3, blue: 0.55), x: 100, y: 140, size: 120)
      blob(Color(red: 0.45, green: 0.45, blue: 1), x: 226, y: 50, size: 100)
      blob(Color(red: 0.3, green: 0.8, blue: 0.5), x: 40, y: 110, size: 80)
    }
    .frame(width: 230, height: 144, alignment: .topLeading)
    .blur(radius: 26)
    .opacity(0.75)
  }

  private func blob(_ color: Color, x: CGFloat, y: CGFloat, size: CGFloat) -> some View {
    Circle().fill(color).frame(width: size, height: size).position(x: x, y: y)
  }
}

/// Rings of coloured dots, as on the Apple Cash card.
private struct CashDots: View {
  private static let colors: [Color] = [
    Color(red: 0.2, green: 0.85, blue: 0.5), Color(red: 0.2, green: 0.7, blue: 1),
    Color(red: 0.6, green: 0.45, blue: 1), Color(red: 1, green: 0.35, blue: 0.55),
    Color(red: 1, green: 0.6, blue: 0.2), Color(red: 1, green: 0.85, blue: 0.25)
  ]

  var body: some View {
    Canvas { context, size in
      let center = CGPoint(x: size.width * 0.82, y: size.height * 0.08)
      for ring in 0..<6 {
        let radius = 10 + CGFloat(ring) * 9
        let count = 8 + ring * 5
        let dot = 2.2 + CGFloat(ring) * 0.35
        for index in 0..<count {
          let angle = CGFloat(index) / CGFloat(count) * 2 * .pi + CGFloat(ring) * 0.3
          let point = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
          let rect = CGRect(x: point.x - dot, y: point.y - dot, width: dot * 2, height: dot * 2)
          let color = Self.colors[(index * Self.colors.count / count + ring) % Self.colors.count]
          context.fill(Path(ellipseIn: rect), with: .color(color.opacity(0.9 - Double(ring) * 0.08)))
        }
      }
    }
  }
}

/// A card's place: in the pile until it is dealt, then at its own height.
private struct Dealt: ViewModifier {
  var isOut: Bool
  var scale: CGFloat
  var y: CGFloat
  var drift: CGFloat
  var tilt: Double

  func body(content: Content) -> some View {
    content
      .scaleEffect(isOut ? scale : 0.8)
      .rotationEffect(.degrees(isOut ? tilt : 0))
      .offset(y: isOut ? y + drift : 44)
      .opacity(isOut ? 1 : 0)
  }
}
