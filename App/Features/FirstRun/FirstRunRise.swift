import SwiftUI

/// Fades and lifts content into place, like the design's `fr-rise`.
private struct FirstRunRise: ViewModifier {
  var risen: Bool
  var delay: Double
  var reduceMotion: Bool

  func body(content: Content) -> some View {
    content
      .opacity(risen ? 1 : 0)
      .offset(y: risen || reduceMotion ? 0 : 18)
      .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.9, bounce: 0).delay(delay), value: risen)
  }
}

extension View {
  func firstRunRise(_ risen: Bool, delay: Double, reduceMotion: Bool) -> some View {
    modifier(FirstRunRise(risen: risen, delay: delay, reduceMotion: reduceMotion))
  }
}
