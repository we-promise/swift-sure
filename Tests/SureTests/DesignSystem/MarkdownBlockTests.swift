import Testing
@testable import Sure

@Suite("Markdown blocks")
struct MarkdownBlockTests {
  @Test("Splits a reply into blocks")
  func splitsAReply() {
    let blocks = MarkdownBlock.parse("""
      ## Summary
      You spent **more** than usual.
      It was mostly rent.

      | Category | Amount |
      |---|---:|
      | Housing | $3,891.70 |
      | Food | $46.31 |

      - First point
      - Second point
      1. Step one
      2) Step two
      ---
      > Worth a look.
      Done.
      """)

    #expect(blocks == [
      .heading("Summary"),
      .paragraph("You spent **more** than usual.\nIt was mostly rent."),
      .table(header: ["Category", "Amount"], rows: [["Housing", "$3,891.70"], ["Food", "$46.31"]]),
      .bullets(["First point", "Second point"]),
      .numbered(["Step one", "Step two"]),
      .rule,
      .quote("Worth a look."),
      .paragraph("Done.")
    ])
  }

  @Test("Keeps text that only looks like markup")
  func keepsLookalikes() {
    // Pipes without a divider row are not a table, and "#tag" is not a heading.
    #expect(MarkdownBlock.parse("| just | pipes |") == [.paragraph("just | pipes")])
    #expect(MarkdownBlock.parse("#tag and **bold start**") == [.paragraph("#tag and **bold start**")])
    #expect(MarkdownBlock.parse("").isEmpty)
  }

  @Test("Code keeps its lines as written, even when the fence never closes")
  func code() {
    #expect(MarkdownBlock.parse("Run:\n```\n  - not a list\n| not | a table |\n```\nDone.") == [
      .paragraph("Run:"),
      .code("  - not a list\n| not | a table |"),
      .paragraph("Done.")
    ])
    #expect(MarkdownBlock.parse("```\nlet x = 1") == [.code("let x = 1")])
  }
}
