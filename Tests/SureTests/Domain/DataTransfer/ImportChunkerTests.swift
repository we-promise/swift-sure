import Testing
@testable import Sure

@Suite("Import chunker")
struct ImportChunkerTests {
  @Test("A file that fits is one part, with its lines in order")
  func onePart() throws {
    #expect(try ImportChunker.split("a\nb\nc\n", maximumBytes: 100) == ["a\nb\nc\n"])
  }

  @Test("Parts are filled in file order and never split a line")
  func ordered() throws {
    let chunks = try ImportChunker.split("aaa\nbbb\ncc\nd", maximumBytes: 8)
    #expect(chunks == ["aaa\nbbb\n", "cc\nd\n"])
    #expect(chunks.allSatisfy { $0.utf8.count <= 8 })
    #expect(chunks.joined() == "aaa\nbbb\ncc\nd\n")
  }

  @Test("Size is counted in bytes, not characters")
  func bytes() throws {
    // "é" is two bytes: each line is four bytes with its line break.
    #expect(try ImportChunker.split("éa\néb\n", maximumBytes: 4) == ["éa\n", "éb\n"])
    #expect(throws: ImportChunker.Failure.lineTooLong) { try ImportChunker.split("ééé\n", maximumBytes: 4) }
  }

  @Test("Blank lines are dropped; Windows line endings are kept with their line")
  func blankLines() throws {
    #expect(try ImportChunker.split("a\n\n  \nb", maximumBytes: 100) == ["a\nb\n"])
    #expect(try ImportChunker.split("a\r\nb\r\n", maximumBytes: 100) == ["a\r\nb\r\n"])
  }

  @Test("A line larger than a part, or a file with nothing in it, is refused")
  func refused() {
    #expect(throws: ImportChunker.Failure.lineTooLong) { try ImportChunker.split("ok\ntoolongline\n", maximumBytes: 8) }
    #expect(throws: ImportChunker.Failure.empty) { try ImportChunker.split("\n \n", maximumBytes: 8) }
    #expect(throws: ImportChunker.Failure.empty) { try ImportChunker.split("", maximumBytes: 8) }
  }
}
