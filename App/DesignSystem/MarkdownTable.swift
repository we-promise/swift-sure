import SwiftUI

/// A table from a reply. Columns that hold numbers line up on the right.
/// A table too wide for the screen scrolls sideways on its own.
struct MarkdownTable: View {
  var header: [String]
  var rows: [[String]]

  private var columnCount: Int {
    max(header.count, rows.map(\.count).max() ?? 0)
  }

  var body: some View {
    let numeric = (0..<columnCount).map(isNumeric)
    ViewThatFits(in: .horizontal) {
      grid(numeric: numeric)
      ScrollView(.horizontal) {
        grid(numeric: numeric)
      }
      .scrollIndicators(.hidden)
    }
  }

  /// A column is numeric when every filled cell in it reads as a figure.
  private func isNumeric(_ column: Int) -> Bool {
    let cells = rows.compactMap { $0.indices.contains(column) ? $0[column] : nil }
      .map { $0.replacingOccurrences(of: "*", with: "") }
      .filter { !$0.isEmpty && $0 != "–" && $0 != "-" }
    guard !cells.isEmpty else { return false }
    return cells.allSatisfy { cell in
      cell.contains(where: \.isNumber)
        && cell.allSatisfy { $0.isNumber || "$€£¥.,%+-−() ".contains($0) }
    }
  }

  private func cell(_ row: [String], _ column: Int) -> String {
    row.indices.contains(column) ? row[column] : ""
  }

  private func grid(numeric: [Bool]) -> some View {
    Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
      GridRow {
        ForEach(0..<columnCount, id: \.self) { column in
          Text(MarkdownText.inline(cell(header, column)))
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .gridColumnAlignment(numeric[column] ? .trailing : .leading)
        }
      }
      ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
        RowRule().gridCellColumns(columnCount)
        GridRow {
          ForEach(0..<columnCount, id: \.self) { column in
            Text(MarkdownText.inline(cell(row, column)))
              .font(SureTheme.small)
              .monospacedDigit()
              .fixedSize(horizontal: numeric[column], vertical: true)
          }
        }
      }
    }
  }
}
