import SwiftUI

/// A pale background and a dark ink of the same hue, for tiles and chips.
struct Tint {
  let background: Color
  let ink: Color

  static let neutral = Tint(background: SureTheme.raised, ink: SureTheme.muted)

  private init(background: Color, ink: Color) {
    self.background = background
    self.ink = ink
  }

  /// From a hue in degrees. The pale fill and dark ink keep readable
  /// contrast whatever the hue, in both light and dark appearance.
  init(hue: Double) {
    let h = hue.truncatingRemainder(dividingBy: 360) / 360
    background = AdaptiveColor.make(
      light: Color(hue: h, saturation: 0.14, brightness: 0.99),
      dark: Color(hue: h, saturation: 0.55, brightness: 0.24)
    )
    ink = AdaptiveColor.make(
      light: Color(hue: h, saturation: 0.85, brightness: 0.42),
      dark: Color(hue: h, saturation: 0.35, brightness: 0.95)
    )
  }

  /// A stable tint for a name, so one institution always gets one colour.
  init(name: String) {
    self.init(hue: Self.hue(forName: name))
  }

  /// Hues spaced well apart, leaving out violet.
  static let palette: [Double] = [205, 160, 25, 340, 95, 185, 45, 0, 130, 225]

  static func hue(forName name: String) -> Double {
    // A simple fixed hash: Swift's own hashing changes between launches.
    var hash: UInt32 = 2_166_136_261
    for byte in name.lowercased().utf8 {
      hash = (hash ^ UInt32(byte)) &* 16_777_619
    }
    return palette[Int(hash % UInt32(palette.count))]
  }
}
