import Foundation

extension FinanceTransaction {
  var editingAmount: Decimal { detail.storedMagnitude ?? amount.decimalValue }
  var permitsAmountChange: Bool { !detail.isSplitParent && !detail.isTransfer }
}

extension TransactionUpdate {
  /// Compare with the record that opened the sheet. A field's presence can
  /// require a higher permission level, even if its value did not change.
  init?(
    editing original: FinanceTransaction, name: String, amount: Decimal,
    classification: TransactionClassification, date: LocalDate, categoryID: UUID?,
    notes: String, merchantID: UUID?, tagIDs: Set<UUID>
  ) {
    self.init()
    if name != original.merchant.trimmingCharacters(in: .whitespacesAndNewlines) { self.name = name }
    if original.permitsAmountChange {
      if amount != original.editingAmount {
        guard let money = Money(decimalValue: amount, currency: original.amount.currency) else { return nil }
        self.amount = money
        // Sure needs the sign when replacing an amount, especially on income.
        self.classification = classification
      } else if (classification == .income) != (original.kind == .income) {
        // Nature alone changes the sign of the exact amount already on Sure.
        self.classification = classification
      }
    }
    if !original.detail.isSplitParent && date != original.date { self.date = date }
    if categoryID != original.detail.categoryID { self.categoryID = categoryID }
    if notes != (original.detail.notes ?? "") { self.notes = notes }
    if merchantID != original.detail.merchantID { self.merchantID = merchantID }
    if tagIDs != Set(original.detail.tagIDs) {
      self.tagIDs = tagIDs.sorted { $0.uuidString < $1.uuidString }
    }
  }
}
