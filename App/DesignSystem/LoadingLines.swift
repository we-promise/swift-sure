import SwiftUI

/// Ghosts of content that is on its way: grey shapes laid out like what will
/// replace them, with a light passing over.
struct LoadingLines: View {
  enum Style {
    /// A figure and lines of text, for a card.
    case lines
    /// Rows that lead with a tile and end in an amount, for a list.
    case rows
  }

  var count = 3
  var label: LocalizedStringKey = "Loading"
  var style = Style.lines

  var body: some View {
    Group {
      switch style {
      case .lines: lines
      case .rows: rows
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .shimmer()
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(label)
  }

  private var lines: some View {
    VStack(alignment: .leading, spacing: 12) {
      ForEach(0..<count, id: \.self) { index in
        bar(height: index == 0 ? 28 : 16)
          .frame(maxWidth: index == 0 ? 180 : (index == count - 1 ? 220 : .infinity), alignment: .leading)
      }
    }
  }

  private var rows: some View {
    VStack(alignment: .leading, spacing: 18) {
      ForEach(0..<count, id: \.self) { index in
        HStack(spacing: 12) {
          Circle().fill(SureTheme.raised).frame(width: 40, height: 40)
          VStack(alignment: .leading, spacing: 8) {
            bar(height: 14).frame(width: index.isMultiple(of: 2) ? 150 : 110)
            bar(height: 10).frame(width: index.isMultiple(of: 2) ? 80 : 100)
          }
          Spacer(minLength: 8)
          bar(height: 14).frame(width: 56)
        }
      }
    }
  }

  private func bar(height: CGFloat) -> some View {
    RoundedRectangle(cornerRadius: 6).fill(SureTheme.raised).frame(height: height)
  }
}
