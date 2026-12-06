import SwiftUI

/// Prose from Sure that can carry figures, such as an insight. In privacy
/// mode each word with a digit in it is blurred, so the sentence still
/// reads but the numbers do not. Otherwise it is a plain `Text`.
struct PrivateProse: View {
  var text: String
  var font: Font
  var color: Color
  @Environment(\.hidesAmounts) private var hidesAmounts

  init(_ text: String, font: Font, color: Color) {
    self.text = text
    self.font = font
    self.color = color
  }

  var body: some View {
    if hidesAmounts {
      WordFlow {
        ForEach(Array(Self.words(text).enumerated()), id: \.offset) { _, word in
          Text(word)
            .font(font)
            .foregroundStyle(color)
            .amountPrivacy(word.contains(where: \.isNumber))
        }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(text)
    } else {
      Text(text)
        .font(font)
        .foregroundStyle(color)
    }
  }

  /// The words with the space after each kept on it, so the layout needs
  /// no spacing of its own and the gaps match the font.
  static func words(_ text: String) -> [String] {
    let parts = text.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
    return parts.enumerated().map { index, word in
      index < parts.count - 1 ? word + " " : word
    }
  }
}

/// Words laid out left to right, onto the next line when one does not fit.
private struct WordFlow: Layout {
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let lines = lines(for: subviews, width: proposal.width ?? .infinity)
    let width = lines.map(\.width).max() ?? 0
    let height = lines.map(\.height).reduce(0, +)
    return CGSize(width: proposal.width.map { min($0, width) } ?? width, height: height)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var y = bounds.minY
    for line in lines(for: subviews, width: bounds.width) {
      var x = bounds.minX
      for index in line.indices {
        let size = subviews[index].sizeThatFits(.unspecified)
        subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
        x += size.width
      }
      y += line.height
    }
  }

  private struct Line {
    var indices: [Int] = []
    var width: CGFloat = 0
    var height: CGFloat = 0
  }

  private func lines(for subviews: Subviews, width: CGFloat) -> [Line] {
    var lines: [Line] = []
    var current = Line()
    for index in subviews.indices {
      let size = subviews[index].sizeThatFits(.unspecified)
      if !current.indices.isEmpty, current.width + size.width > width {
        lines.append(current)
        current = Line()
      }
      current.indices.append(index)
      current.width += size.width
      current.height = max(current.height, size.height)
    }
    if !current.indices.isEmpty { lines.append(current) }
    return lines
  }
}
