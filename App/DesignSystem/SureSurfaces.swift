import SwiftUI

extension View {
  /// A panel holding rows edge to edge, with the card corner radius.
  func rowGroup() -> some View {
    background(SureTheme.surface, in: .rect(cornerRadius: SureTheme.cardRadius))
      .clipShape(.rect(cornerRadius: SureTheme.cardRadius))
  }

  /// The padded panel of a card.
  func cardSurface() -> some View {
    padding(SureTheme.cardPadding)
      .background(SureTheme.surface, in: .rect(cornerRadius: SureTheme.cardRadius))
  }

  /// The page background of a screen.
  func screenBackground() -> some View {
    background(SureTheme.ground.ignoresSafeArea())
  }
}
