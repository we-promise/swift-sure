import SwiftUI

/// A small tile with one letter, in the pale tint of whatever it stands for.
struct LetterTile: View {
  let name: String
  let tint: Tint
  var round = false

  var body: some View {
    Text(name.trimmingCharacters(in: .whitespaces).prefix(1).uppercased())
      .font(SureTheme.bodyStrong)
      .foregroundStyle(tint.ink)
      .frame(width: 40, height: 40)
      .background(tint.background, in: .rect(cornerRadius: round ? 20 : SureTheme.tileRadius))
      .accessibilityHidden(true)
  }
}
