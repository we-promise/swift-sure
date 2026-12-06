import Foundation

/// What a person changed on a bill. Only the fields Sure lets a client change
/// are here, and a nil field is left as it is.
struct BillChanges: Equatable, Sendable {
  var dayOfMonth: Int?
  /// Sent with a new day, so the next date Sure expects follows it.
  var nextExpectedDate: LocalDate?
  var autopay: Bool?
  /// Empty clears the notes.
  var notes: String?
  /// Empty clears the link.
  var paymentLink: String?

  var isEmpty: Bool { self == BillChanges() }
}
