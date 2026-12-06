/// A file the person picked to import, read as text.
struct ImportFile: Equatable, Sendable {
  var name: String
  var content: String

  /// A Sure export is NDJSON; anything else is taken to be a CSV.
  var kind: ImportKind {
    let lowered = name.lowercased()
    return lowered.hasSuffix(".ndjson") || lowered.hasSuffix(".jsonl") ? .sure : .transactions
  }
}
