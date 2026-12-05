import Foundation

/// A slow field of colour for the setup screens: spots that drift, warp and
/// swirl under film grain. Each step gets its own, all in Sure's greens.
struct SureSky: Equatable, Sendable {
  /// sRGB colours, 2 to 10. Dark ones keep white text readable.
  var colors: [UInt32]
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

  /// Night with Sure green coming through.
  static let forest = SureSky(colors: [0x0B0B0B, 0x06120C, 0x05603A, 0x10A861, 0x0B0B0B])
  /// Brighter: green up to mint, for the moments that are good news.
  static let mint = SureSky(colors: [0x0B0B0B, 0x078C52, 0x2FD483, 0xD1FADF, 0x05603A], swirl: 0.7, start: 40)
  /// Green leaning to teal, like the lake it replaces.
  static let lagoon = SureSky(colors: [0x061014, 0x05603A, 0x0E7C86, 0x2FD483, 0x0B0B0B], distortion: 1, start: 90)
  /// Mostly night, one ember of green: for forms, where text comes first.
  static let dusk = SureSky(colors: [0x0B0B0B, 0x0B0B0B, 0x05603A, 0x0B0B0B, 0x10A861], swirl: 0.3, start: 140)
}
