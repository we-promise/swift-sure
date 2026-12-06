import Foundation

/// The JSON body of `POST /api/v1/imports` and `POST /api/v1/imports/preflight`.
/// The file goes in `raw_file_content` as text; a field that is not set is
/// left out, so Sure applies its own default.
struct ImportRequestDTO: Encodable {
  var rawFileContent: String
  var type: String
  var accountID: String?
  /// `"true"` queues the import for processing. Never sent with a preflight.
  var publish: String?
  var dateColLabel: String?
  var amountColLabel: String?
  var nameColLabel: String?
  var categoryColLabel: String?
  var tagsColLabel: String?
  var notesColLabel: String?
  var accountColLabel: String?
  var currencyColLabel: String?
  var dateFormat: String?
  var numberFormat: String?
  var signageConvention: String?
  var colSep: String?

  init(_ draft: ImportDraft, publish: Bool) {
    rawFileContent = draft.content
    type = draft.kind.rawValue
    self.publish = publish ? "true" : nil
    // Everything below describes a CSV; a Sure export describes itself.
    guard draft.kind == .transactions else { return }
    accountID = draft.accountID?.uuidString.lowercased()
    dateColLabel = draft.columns.date
    amountColLabel = draft.columns.amount
    nameColLabel = draft.columns.name
    categoryColLabel = draft.columns.category
    tagsColLabel = draft.columns.tags
    notesColLabel = draft.columns.notes
    accountColLabel = draft.columns.account
    currencyColLabel = draft.columns.currency
    dateFormat = draft.dateFormat
    numberFormat = draft.numberFormat?.rawValue
    signageConvention = draft.signage?.rawValue
    colSep = draft.separator?.rawValue
  }

  enum CodingKeys: String, CodingKey {
    case type, publish
    case rawFileContent = "raw_file_content"
    case accountID = "account_id"
    case dateColLabel = "date_col_label"
    case amountColLabel = "amount_col_label"
    case nameColLabel = "name_col_label"
    case categoryColLabel = "category_col_label"
    case tagsColLabel = "tags_col_label"
    case notesColLabel = "notes_col_label"
    case accountColLabel = "account_col_label"
    case currencyColLabel = "currency_col_label"
    case dateFormat = "date_format"
    case numberFormat = "number_format"
    case signageConvention = "signage_convention"
    case colSep = "col_sep"
  }
}
