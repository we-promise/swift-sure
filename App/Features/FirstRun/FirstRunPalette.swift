import SwiftUI

/// Sure brand colors used by the first-run artwork. First run always renders
/// light cards over a dark photo, so these do not adapt to dark mode.
enum FirstRunPalette {
  static let green = Color(hex: 0x10A861)
  /// Sure green lifted for use on the dark photo: buttons, ticks, outlines.
  static let bright = Color(hex: 0x74C455)
  static let greenDark = Color(hex: 0x078C52)
  static let chartInk = Color(hex: 0x171717)
  static let chartLabel = Color(hex: 0x737373)
  static let previousLine = Color(hex: 0xCFCFCF)
  static let glow = Color(hex: 0x05603A)
  static let night = Color(hex: 0x0B0B0B)
  /// The logo's leaf green and that green taken darker, for setup's skies.
  static let logoGreen = Color(hex: 0x60A944)
  static let logoGreenDark = Color(hex: 0x2C5420)

  static func color(_ tint: FirstRunShowcase.Tint) -> Color {
    switch tint {
    case .food: Color(hex: 0xFF692E)
    case .shopping: Color(hex: 0xF23E94)
    case .transport: Color(hex: 0x875BF7)
    }
  }
}

private extension Color {
  init(hex: UInt32) {
    self.init(
      red: Double((hex >> 16) & 0xFF) / 255,
      green: Double((hex >> 8) & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255
    )
  }
}
