import Foundation

/// One block of a reply, as far as the app lays Markdown out.
enum MarkdownBlock: Equatable, Sendable {
  case heading(String)
  case paragraph(String)
  case bullets([String])
  case numbered([String])
  case table(header: [String], rows: [[String]])
  case quote(String)
  case code(String)
  case rule

  /// Splits Markdown into blocks. Anything it does not recognise becomes a
  /// paragraph, so no text is ever dropped.
  static func parse(_ markdown: String) -> [MarkdownBlock] {
    var parser = Parser()
    for line in markdown.components(separatedBy: .newlines) {
      parser.read(line)
    }
    return parser.finish()
  }

  private struct Parser {
    private var blocks: [MarkdownBlock] = []
    private var paragraph: [String] = []
    private var bullets: [String] = []
    private var numbered: [String] = []
    private var quote: [String] = []
    private var table: [[String]] = []
    private var code: [String]?

    mutating func read(_ rawLine: String) {
      let line = rawLine.trimmingCharacters(in: .whitespaces)
      if line.hasPrefix("```") {
        if let lines = code {
          blocks.append(.code(lines.joined(separator: "\n")))
          code = nil
        } else {
          flush()
          code = []
        }
      } else if code != nil {
        code?.append(rawLine)
      } else if line.isEmpty {
        flush()
      } else if line.hasPrefix("|") {
        flush(unless: \.table)
        table.append(Self.cells(in: line))
      } else if let text = Self.headingText(line) {
        flush()
        blocks.append(.heading(text))
      } else if line.count >= 3, line.allSatisfy({ $0 == "-" || $0 == "*" || $0 == "_" }) {
        flush()
        blocks.append(.rule)
      } else if let text = Self.bulletText(line) {
        flush(unless: \.bullets)
        bullets.append(text)
      } else if let text = Self.numberedText(line) {
        flush(unless: \.numbered)
        numbered.append(text)
      } else if line.hasPrefix("> ") {
        flush(unless: \.quote)
        quote.append(String(line.dropFirst(2)))
      } else {
        flush(unless: \.paragraph)
        paragraph.append(line)
      }
    }

    mutating func finish() -> [MarkdownBlock] {
      // A fence that never closed still shows what was inside it.
      if let lines = code { blocks.append(.code(lines.joined(separator: "\n"))) }
      flush()
      return blocks
    }

    /// Ends whatever is being collected, except the kind the next line continues.
    private mutating func flush<Lines: Collection>(unless continuing: KeyPath<Parser, Lines>) {
      guard self[keyPath: continuing].isEmpty else {
        return
      }
      flush()
    }

    private mutating func flush() {
      if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: "\n"))) }
      if !bullets.isEmpty { blocks.append(.bullets(bullets)) }
      if !numbered.isEmpty { blocks.append(.numbered(numbered)) }
      if !quote.isEmpty { blocks.append(.quote(quote.joined(separator: "\n"))) }
      if !table.isEmpty {
        // A real table has a header, a row of dashes, then the rows.
        if table.count >= 2, Self.isDivider(table[1]) {
          blocks.append(.table(header: table[0], rows: Array(table.dropFirst(2))))
        } else {
          blocks.append(.paragraph(table.map { $0.joined(separator: " | ") }.joined(separator: "\n")))
        }
      }
      paragraph = []
      bullets = []
      numbered = []
      quote = []
      table = []
    }

    private static func cells(in line: String) -> [String] {
      var parts = line.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
      if parts.first == "" { parts.removeFirst() }
      if parts.last == "" { parts.removeLast() }
      return parts
    }

    private static func isDivider(_ cells: [String]) -> Bool {
      !cells.isEmpty && cells.allSatisfy { cell in
        cell.contains("-") && cell.allSatisfy { $0 == "-" || $0 == ":" || $0 == " " }
      }
    }

    private static func headingText(_ line: String) -> String? {
      let hashes = line.prefix { $0 == "#" }
      guard (1...6).contains(hashes.count) else { return nil }
      let rest = line.dropFirst(hashes.count)
      guard rest.hasPrefix(" ") else { return nil }
      return rest.trimmingCharacters(in: .whitespaces)
    }

    private static func bulletText(_ line: String) -> String? {
      for marker in ["- ", "* ", "+ ", "• "] where line.hasPrefix(marker) {
        return String(line.dropFirst(marker.count)).trimmingCharacters(in: .whitespaces)
      }
      return nil
    }

    private static func numberedText(_ line: String) -> String? {
      let digits = line.prefix { $0.isNumber }
      guard !digits.isEmpty, digits.count <= 3 else { return nil }
      let rest = line.dropFirst(digits.count)
      guard rest.hasPrefix(". ") || rest.hasPrefix(") ") else { return nil }
      return rest.dropFirst(2).trimmingCharacters(in: .whitespaces)
    }
  }
}
