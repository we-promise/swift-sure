import SwiftUI

/// Lays out an assistant reply: headings, paragraphs, lists, tables, quotes
/// and code.
struct MarkdownText: View {
  private let blocks: [MarkdownBlock]

  init(source: String) {
    blocks = MarkdownBlock.parse(source)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
        view(for: block)
      }
    }
    .font(SureTheme.body)
    .foregroundStyle(SureTheme.text)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder
  private func view(for block: MarkdownBlock) -> some View {
    switch block {
    case .heading(let text):
      Text(Self.inline(text))
        .font(SureTheme.font(18, .semibold, relativeTo: .headline))
        .padding(.top, 4)
    case .paragraph(let text):
      Text(Self.inline(text))
    case .bullets(let items):
      list(items) { _ in "•" }
    case .numbered(let items):
      list(items) { "\($0 + 1)." }
    case .table(let header, let rows):
      MarkdownTable(header: header, rows: rows)
    case .quote(let text):
      HStack(alignment: .top, spacing: 10) {
        Capsule()
          .fill(SureTheme.rule)
          .frame(width: 3)
        Text(Self.inline(text))
          .foregroundStyle(SureTheme.muted)
      }
    case .code(let text):
      ScrollView(.horizontal) {
        Text(text)
          .font(.system(.callout, design: .monospaced))
          .padding(10)
      }
      .scrollIndicators(.hidden)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(SureTheme.raised, in: .rect(cornerRadius: SureTheme.tileRadius))
    case .rule:
      RowRule()
    }
  }

  private func list(_ items: [String], marker: @escaping (Int) -> String) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      ForEach(Array(items.enumerated()), id: \.offset) { index, item in
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text(marker(index))
            .foregroundStyle(SureTheme.muted)
            .monospacedDigit()
          Text(Self.inline(item))
        }
      }
    }
  }

  /// Bold, italics, code and links inside one piece of text.
  static func inline(_ text: String) -> AttributedString {
    let options = AttributedString.MarkdownParsingOptions(
      interpretedSyntax: .inlineOnlyPreservingWhitespace
    )
    return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
  }
}
