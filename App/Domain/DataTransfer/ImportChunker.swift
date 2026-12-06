/// Cuts a Sure export (NDJSON) into parts Sure will take, without ever
/// splitting a line and without changing the order of the lines: Sure reads
/// the parts in sequence, and later lines may refer to earlier ones.
enum ImportChunker {
  enum Failure: Error, Equatable {
    /// One line alone is larger than a part may be.
    case lineTooLong
    case empty
  }

  static func split(_ content: String, maximumBytes: Int) throws -> [String] {
    var chunks: [String] = []
    var current = ""
    var currentBytes = 0
    // Walked as bytes: a Sure export can be many megabytes.
    for slice in content.utf8.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: true) {
      let line = Substring(slice)
      guard line.contains(where: { !$0.isWhitespace }) else { continue }
      let bytes = slice.count + 1
      guard bytes <= maximumBytes else { throw Failure.lineTooLong }
      if currentBytes + bytes > maximumBytes {
        chunks.append(current)
        current = ""
        currentBytes = 0
      }
      current += line
      current += "\n"
      currentBytes += bytes
    }
    if !current.isEmpty { chunks.append(current) }
    guard !chunks.isEmpty else { throw Failure.empty }
    return chunks
  }
}
