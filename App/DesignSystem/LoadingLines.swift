import SwiftUI

/// Ghosts of content that is on its way: grey shapes laid out like what will
/// replace them, with a light passing over.
struct LoadingLines: View {
  enum Style {
    /// A figure and lines of text, for a card.
    case lines
    /// Rows that lead with a tile and end in an amount, for a list.
    case rows
    case chart
  }

  var count = 3
  var label: LocalizedStringKey = "Loading"
  var style = Style.lines

  var body: some View {
    Group {
      switch style {
      case .lines: lines
      case .rows: rows
      case .chart:
        VStack(alignment: .leading, spacing: 16) {
          lines
          RoundedRectangle(cornerRadius: SureTheme.tileRadius)
            .fill(SureTheme.raised)
            .frame(minHeight: 170, idealHeight: 170, maxHeight: .infinity)
          bar(height: 16)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(label)
    .shimmer()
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
    VStack(alignment: .leading, spacing: 0) {
      ForEach(0..<count, id: \.self) { index in
        if index > 0 { RowRule(inset: .text) }
        HStack(spacing: 12) {
          RoundedRectangle(cornerRadius: SureTheme.tileRadius).fill(SureTheme.raised).frame(width: 40, height: 40)
          VStack(alignment: .leading, spacing: 8) {
            bar(height: 14).frame(maxWidth: index.isMultiple(of: 2) ? 150 : 110)
            bar(height: 10).frame(maxWidth: index.isMultiple(of: 2) ? 80 : 100)
          }
          Spacer(minLength: 0)
          bar(height: 14).frame(width: 56)
        }
        .frame(minHeight: 68)
      }
    }
  }

  private func bar(height: CGFloat) -> some View {
    RoundedRectangle(cornerRadius: 6).fill(SureTheme.raised).frame(height: height)
  }
}

/// A list with the same heading inset and row height as the open Duo.
struct LoadingRowGroup: View {
  var count: Int
  var label: LocalizedStringKey

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      RoundedRectangle(cornerRadius: 6)
        .fill(SureTheme.raised)
        .frame(width: 128, height: 20)
        .shimmer()
        .accessibilityHidden(true)
      LoadingLines(count: count, label: label, style: .rows)
    }
    .padding(.horizontal, SureTheme.margin)
    .padding(.top, SureTheme.cardPadding)
    .rowGroup()
  }
}
