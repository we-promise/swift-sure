import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Builds colours that differ between light and dark appearance.
///
/// SwiftUI can ask for these on a background thread while it draws an
/// animation, so the choice between the two is made in code that is not tied
/// to the main actor.
enum AdaptiveColor {
  static func make(light: Color, dark: Color) -> Color {
    #if canImport(UIKit) && !os(watchOS)
    let light = UIColor(light)
    let dark = UIColor(dark)
    return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    #elseif canImport(AppKit)
    let light = NSColor(light)
    let dark = NSColor(dark)
    return Color(nsColor: NSColor(name: nil) { appearance in
      appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
    })
    #else
    return light
    #endif
  }
}

extension Color {
  init(rgb: UInt32) {
    self.init(
      red: Double((rgb >> 16) & 0xFF) / 255,
      green: Double((rgb >> 8) & 0xFF) / 255,
      blue: Double(rgb & 0xFF) / 255
    )
  }

  /// A colour with separate values for light and dark appearance.
  init(light: UInt32, dark: UInt32) {
    self = AdaptiveColor.make(light: Color(rgb: light), dark: Color(rgb: dark))
  }
}
