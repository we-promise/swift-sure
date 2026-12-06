import Foundation

/// The words for an export's state, kept apart from the view so they can be
/// tested.
enum ExportText {
  static func status(_ export: DataExport) -> String {
    switch export.status {
    case .pending: return String(localized: "Waiting to start")
    case .processing: return String(localized: "Being prepared")
    case .failed: return String(localized: "Failed")
    case .completed:
      guard export.isDownloadable else { return String(localized: "Finished, but the file is no longer kept") }
      guard let bytes = export.byteSize else { return String(localized: "Ready") }
      return String(localized: "Ready · \(Int64(bytes).formatted(.byteCount(style: .file)))")
    }
  }
}
