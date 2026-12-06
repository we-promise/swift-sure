import SwiftUI

/// Setup's colours in both appearances: night with white ink in dark mode,
/// pale mint with near-black ink in light mode. Glass is always ink at a low
/// opacity, so one value serves both.
enum SetupPalette {
  /// Text, icons and, thinned out, glass fills and hairlines.
  static let ink = Color(light: 0x171717, dark: 0xFFFFFF)
  /// What sits on a shape filled with `ink`.
  static let onInk = Color(light: 0xFFFFFF, dark: 0x171717)
  /// Behind everything, and the shade laid over a sky.
  static let ground = Color(light: 0xF6FAF3, dark: 0x0B0B0B)
  /// The still breath of green in a plain step's corner.
  static let glow = Color(light: 0x8FCB78, dark: 0x2C5420)
  /// Focus rings and other thin green lines.
  static let accent = Color(light: 0x3E7A2B, dark: 0x74C455)
  static let problem = Color(light: 0xB42318, dark: 0xFF8C80)
}
