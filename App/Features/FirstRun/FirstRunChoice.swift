/// One way to start, shown as a row on the "Where's your money?" step.
struct FirstRunChoice: Equatable, Identifiable, Sendable {
  enum Kind: Equatable, Sendable {
    /// Wallet accounts read on this iPhone. Free.
    case wallet
    /// The person's own Sure server. Needs a subscription.
    case server
    /// Sure's public demo. Free.
    case demo
  }

  var kind: Kind
  var title: String
  /// Short price or status tag beside the title, e.g. "Free".
  var badge: String
  var detail: String
  /// Second line under `detail`: where the data lives, or what it costs.
  var note: String?
  var accessibilityHint: String
  var isEnabled = true

  var id: Kind { kind }
}
