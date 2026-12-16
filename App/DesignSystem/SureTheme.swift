import SwiftUI

/// The app's look in one place: colours, type and measurements.
///
/// The rules behind it: colour belongs on data, not on buttons and bars.
/// Categories and institutions get a pale tint of their own colour. Surfaces
/// are flat, with one large corner radius. Money coming in is green with a
/// plus sign, and red is kept for what is actually over or wrong.
///
/// Screens are moving to this look one at a time. `canvas`, `ink` and
/// `highlight` belong to the earlier look and go when the last screen has moved.
enum SureTheme {
  // MARK: Earlier look

  static let canvas = Color(red: 0.965, green: 0.96, blue: 0.94)
  static let ink = Color(red: 0.09, green: 0.11, blue: 0.15)
  static let highlight = Color(red: 0.820, green: 0.980, blue: 0.875)

  /// Sure's green: the app tint.
  static let accent = Color(red: 0.376, green: 0.663, blue: 0.267)

  // MARK: Colour

  static let ground = Color(light: 0xF3F5F7, dark: 0x000000)
  static let surface = Color(light: 0xFFFFFF, dark: 0x111111)
  static let raised = Color(light: 0xEEF1F4, dark: 0x222222)
  static let rule = Color(light: 0xEEF0F2, dark: 0x1E1E1E)
  /// The empty part of a bar, and the quieter of two series in a chart.
  static let track = Color(light: 0xDDE1E6, dark: 0x2B2B2B)
  static let text = Color(light: 0x1B1D1F, dark: 0xFFFFFF)
  static let muted = Color(light: 0x5C6064, dark: 0xB4B4B4)
  /// What the person says in Chat, and its Send button: the wordmark's green,
  /// deep in light mode and bright in dark, with ink that reads on each.
  static let chat = Color(light: 0x2C5420, dark: 0x74C455)
  static let onChat = Color(light: 0xFFFFFF, dark: 0x10200B)
  /// A reply in Chat: the faintest wash of that green over the page.
  static let chatReply = Color(light: 0xEAF4E4, dark: 0x16210F)
  /// The fill of the one prominent control on a screen, and what sits on it.
  static let primary = Color(light: 0x1B1D1F, dark: 0xFFFFFF)
  static let onPrimary = Color(light: 0xFFFFFF, dark: 0x000000)
  static let positive = Color(light: 0x2F7A45, dark: 0x3FC07A)
  static let negative = Color(light: 0xC41C29, dark: 0xE5566F)
  static let warning = Color(light: 0x92400E, dark: 0xD9A441)

  static let receiptReview = Color(light: 0x155B9B, dark: 0x9DCBFF)
  static let receiptReviewFill = Color(light: 0xE6F1FF, dark: 0x122E4C)
  static let receiptChoiceFill = Color(light: 0xFFF0D4, dark: 0x39260C)
  static let bankTile = Color(light: 0x176658, dark: 0x216F62)
  static let creditTile = Color(light: 0x324E9B, dark: 0x405FAC)

  // MARK: Measurements

  static let cardRadius: CGFloat = 20
  static let tileRadius: CGFloat = 10
  static let gap: CGFloat = 16
  static let cardPadding: CGFloat = 20
  static let margin: CGFloat = 16

  // MARK: Type

  static let fontName = "Manrope"

  /// Manrope at a size that follows the person's text-size setting.
  static func font(_ size: CGFloat, _ weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
    .custom(fontName, size: size, relativeTo: style).weight(weight)
  }

  static let title = font(28, .semibold, relativeTo: .title)
  static let section = font(20, .regular, relativeTo: .title3)
  static let figure = font(32, .semibold, relativeTo: .largeTitle)
  static let body = font(16, .regular, relativeTo: .body)
  static let bodyStrong = font(16, .semibold, relativeTo: .body)
  static let small = font(14, .regular, relativeTo: .subheadline)
  static let smallStrong = font(14, .semibold, relativeTo: .subheadline)

  /// Icons in buttons and rows.
  static let glyph = Font.system(size: 17, weight: .medium)
  /// Chevrons and other small marks beside text.
  static let glyphSmall = Font.system(size: 12, weight: .semibold)

  static func accountColor(_ name: String) -> Color {
    switch name {
    case "teal": .teal
    case "purple": .purple
    case "orange": .orange
    default: .blue
    }
  }
}

import UIKit

extension SureTheme {
  /// Pushed screens and sheets keep the system's bar, with the title in
  /// Manrope like the rest of the app. Call once at launch.
  @MainActor
  static func applyBarFonts() {
    let descriptor = UIFontDescriptor(fontAttributes: [
      .family: fontName,
      .traits: [UIFontDescriptor.TraitKey.weight: UIFont.Weight.semibold]
    ])
    let title = UIFontMetrics(forTextStyle: .headline).scaledFont(for: UIFont(descriptor: descriptor, size: 17))
    UINavigationBar.appearance().titleTextAttributes = [.font: title]
  }
}
