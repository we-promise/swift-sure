import Foundation

/// What a security cost on one day.
struct SecurityPrice: Equatable, Identifiable {
  var id: UUID
  var date: LocalDate
  /// Sure's own wording of the price.
  var price: String
  /// The exact price.
  var amount: Decimal
  var currency: CurrencyCode
  /// Not final yet: Sure may still correct it.
  var isProvisional: Bool
}
