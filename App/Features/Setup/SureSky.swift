import Foundation

/// A slow field of colour for the setup screens: spots that drift, warp and
/// swirl under film grain. Each step gets its own, all in Sure's greens.
struct SureSky: Equatable, Sendable {
  /// sRGB colours for dark mode, 2 to 10. Dark ones keep white text readable.
  var colors: [UInt32]
  /// The same sky for light mode: pale, so near-black text stays readable.
  var lightColors: [UInt32]
  /// Organic warp of the spots, 0 to 1.
  var distortion: Float = 0.9
  /// Vortex around the centre, 0 to 1.
  var swirl: Float = 0.5
  /// Grain on the spots' edges, 0 to 1.
  var grainMixer: Float = 0.3
  /// Film grain over everything, 0 to 1.
  var grainOverlay: Float = 0.3
  /// Animation seconds per real second.
  var speed: Double = 0.15
  /// Where in its drift the sky starts, so two skies never open alike.
  var start: Double = 0

  // Every colour comes from the logo: its leaf green 0x60A944, its mint
  // 0xD1FADF, and that green taken darker for night or paler for day. No
  // other greens.

  /// Night with the logo's green coming through.
  static let forest = SureSky(colors: [0x191D18, 0x20301C, 0x385F2D, 0x60A944, 0x191D18], lightColors: [0xEAF6E4, 0xD1FADF, 0x8FCB78, 0x60A944, 0xBFE8B4])
  /// Brighter: green up to the logo's mint, for the moments that are good news.
  static let mint = SureSky(colors: [0x191D18, 0x3E7A2B, 0x60A944, 0xD1FADF, 0x385F2D], lightColors: [0xD1FADF, 0x8FCB78, 0x60A944, 0xF6FAF3, 0xA9D898], swirl: 0.7, start: 40)
  /// More green than night, for while something is happening.
  static let lagoon = SureSky(colors: [0x20301C, 0x385F2D, 0x60A944, 0x2C4924, 0x191D18], lightColors: [0xD1FADF, 0x8FCB78, 0x60A944, 0xEAF6E4, 0xA9D898], distortion: 1, start: 90)
  /// Mostly night, one ember of green: where text comes first.
  static let dusk = SureSky(colors: [0x191D18, 0x191D18, 0x2C4924, 0x191D18, 0x385F2D], lightColors: [0xF6FAF3, 0xD1FADF, 0xA9D898, 0xEAF6E4, 0xBFE8B4], swirl: 0.3, grainMixer: 0.1, grainOverlay: 0.08, start: 140)

  /// This sky with the colours for one appearance in `colors`.
  func resolved(isLight: Bool) -> SureSky {
    guard isLight else { return self }
    var sky = self
    sky.colors = lightColors
    // Grain mixes toward black as well as white, which reads as dirt on pale colours.
    sky.grainOverlay = grainOverlay * 0.35
    sky.grainMixer = grainMixer * 0.6
    return sky
  }
}
