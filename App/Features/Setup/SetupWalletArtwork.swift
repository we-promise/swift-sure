import SwiftUI

/// The three things Wallet shares, stacked as Wallet stacks them so each
/// name shows: Savings, Apple Cash and Apple Card. Drawn here to look like the cards in Wallet; Apple's own card art
/// and logo are not ours to ship.
struct SetupWalletArtwork: View {
  var body: some View {
    ZStack {
      card("Savings") {
        LinearGradient(
          colors: [Color(red: 0.16, green: 0.42, blue: 0.3), Color(red: 0.05, green: 0.2, blue: 0.14)],
          startPoint: .topLeading, endPoint: .bottomTrailing
        )
      }
      .foregroundStyle(.white)
      .scaleEffect(0.88)
      .offset(y: -56)

      card("Apple Cash") {
        ZStack {
          Color(white: 0.07)
          CashDots()
        }
      }
      .foregroundStyle(.white)
      .scaleEffect(0.94)
      .offset(y: -22)

      card("Apple Card") {
        ZStack {
          Color(white: 0.97)
          SpendingGlow()
        }
      }
      .foregroundStyle(Color(white: 0.2))
      .offset(y: 18)
    }
    .frame(height: 210)
    .accessibilityHidden(true)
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
