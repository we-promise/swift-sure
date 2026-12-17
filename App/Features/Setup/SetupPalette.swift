import SwiftUI

/// Setup uses white ink on charcoal in dark mode and near-black ink on mint in light mode.
enum SetupPalette {
  /// Text, icons and, thinned out, glass fills and hairlines.
  static let ink = Color(light: 0x171717, dark: 0xFFFFFF)
  /// What sits on a shape filled with `ink`.
  static let onInk = Color(light: 0xFFFFFF, dark: 0x171717)
  /// Behind everything, and the shade laid over a sky.
  static let ground = Color(light: 0xF6FAF3, dark: 0x191D18)
  /// A consistent base keeps cards distinct from both the ground and moving sky.
  static let panel = Color(light: 0xF6FAF3, dark: 0x4B574B)
  static let group = AdaptiveColor.make(light: ink.opacity(0.06), dark: panel.opacity(0.85))
  static let control = AdaptiveColor.make(light: ink.opacity(0.08), dark: panel.opacity(0.9))
  private static let raisedPanel = Color(rgb: 0x515D50)
  static let pressedControl = AdaptiveColor.make(light: ink.opacity(0.16), dark: raisedPanel)
  static let selectedControl = AdaptiveColor.make(light: ink.opacity(0.18), dark: raisedPanel)
  static let notification = AdaptiveColor.make(light: ink.opacity(0.1), dark: panel)
  static let groupDetail = AdaptiveColor.make(light: ink.opacity(0.65), dark: ink.opacity(0.8))
  static let panelDetail = AdaptiveColor.make(light: ink.opacity(0.7), dark: ink.opacity(0.8))
  /// The still breath of green in a plain step's corner.
  static let glow = Color(light: 0x8FCB78, dark: 0x426D35)
  /// Focus rings and other thin green lines.
  static let accent = Color(light: 0x3E7A2B, dark: 0x74C455)
  static let placeholder = AdaptiveColor.make(light: ink.opacity(0.4), dark: ink.opacity(0.72))
  static let codePlaceholder = AdaptiveColor.make(light: ink.opacity(0.3), dark: ink.opacity(0.72))
  static let problem = Color(light: 0xB42318, dark: 0xFF8C80)
}
