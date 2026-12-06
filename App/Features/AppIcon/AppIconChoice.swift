import SwiftUI

#if os(iOS)
import UIKit
#endif

/// The home-screen icons the app can wear. All are Sure's own wordmark in
/// other colours; the default is the official icon.
///
/// Each alternate has an app icon set named `AppIcon-<rawValue>` and a small
/// `AppIconPreview-<rawValue>` image for the picker, since iOS cannot load an
/// app icon set as an image. The alternates are listed in
/// `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES` in `Project.json`.
enum AppIconChoice: String, CaseIterable, Identifiable, Sendable {
  case sure = "Sure"
  case night = "Night"
  case paper = "Paper"
  case forest = "Forest"
  case mono = "Mono"
  case ocean = "Ocean"
  case sunset = "Sunset"
  case lilac = "Lilac"

  var id: String { rawValue }

  var title: LocalizedStringKey {
    switch self {
    case .sure: "Sure"
    case .night: "Night"
    case .paper: "Paper"
    case .forest: "Forest"
    case .mono: "Mono"
    case .ocean: "Ocean"
    case .sunset: "Sunset"
    case .lilac: "Lilac"
    }
  }

  /// The name iOS knows the icon by. Nil is the primary icon.
  var alternateIconName: String? {
    self == .sure ? nil : "AppIcon-\(rawValue)"
  }

  var previewImageName: String { "AppIconPreview-\(rawValue)" }

  init(alternateIconName: String?) {
    self = Self.allCases.first { $0.alternateIconName == alternateIconName } ?? .sure
  }
}

#if os(iOS)
/// Reads and changes the icon on the home screen.
@MainActor
enum AppIconSwitcher {
  static var supportsAlternateIcons: Bool { UIApplication.shared.supportsAlternateIcons }

  static var current: AppIconChoice {
    AppIconChoice(alternateIconName: UIApplication.shared.alternateIconName)
  }

  /// iOS shows its own short note that the icon changed.
  static func set(_ choice: AppIconChoice) async throws {
    guard choice != current else { return }
    try await UIApplication.shared.setAlternateIconName(choice.alternateIconName)
  }
}
#endif
