import SwiftUI

/// A hairline between rows inside a card.
struct RowRule: View {
  /// Where the line starts, so it lines up with the text of the rows.
  enum Inset: CGFloat {
    /// Full width, for rows in a padded card.
    case none = 0
    /// Rows whose text starts at the edge padding.
    case text = 16
    /// Rows that lead with a 40pt tile or icon.
    case tile = 68
  }

  var inset = Inset.none

  var body: some View {
    Rectangle()
      .fill(SureTheme.rule)
      .frame(height: 1)
      .padding(.leading, inset.rawValue)
  }
}
