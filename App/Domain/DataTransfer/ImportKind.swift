/// The kinds of import this app can start. Sure names more kinds; the others
/// are listed and shown, but only started in Sure on the web.
enum ImportKind: String, CaseIterable, Equatable, Sendable {
  /// A CSV of transactions.
  case transactions = "TransactionImport"
  /// A Sure export, as NDJSON.
  case sure = "SureImport"
}
