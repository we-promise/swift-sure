import Foundation

/// Why an import or export did not go through, in words for the person.
/// Raw server text never ends up here.
struct DataTransferFailure: Error, Equatable {
  enum Operation: Equatable {
    case checkingFile, importing, exporting, downloading, reading
  }

  var message: String
  var isCancellation = false

  init(_ error: any Error, during operation: Operation) {
    if let file = error as? ImportFileFailure {
      message = Self.message(for: file)
      return
    }
    if let chunking = error as? ImportChunker.Failure {
      message = switch chunking {
      case .lineTooLong: String(localized: "One line of this file is too large for Sure to take.")
      case .empty: String(localized: "This file has nothing in it.")
      }
      return
    }
    if let api = error as? SureAPIError, let specific = Self.message(for: api, during: operation) {
      message = specific
      return
    }
    let failure = DataFailure(error)
    isCancellation = failure == .cancelled
    message = switch (failure, operation) {
    case (.authorization, .reading), (.authorization, .downloading):
      String(localized: "This sign-in isn’t allowed to see this.")
    case (.authorization, _):
      String(localized: "This sign-in can only read. Use an API key that can also write.")
    case (.offline, .importing):
      String(localized: "Couldn’t reach Sure. Check Imports before trying again, in case it got through.")
    case (.offline, _):
      String(localized: "Couldn’t reach Sure.")
    case (.validation, .checkingFile):
      String(localized: "Sure couldn’t read this file. Check that it is a CSV or a Sure export.")
    case (.validation, .importing):
      String(localized: "Sure didn’t accept this file. If it kept the upload, it is listed under Imports.")
    case (.unavailable, .downloading):
      String(localized: "Sure no longer has this export. Ask for a new one.")
    case (.unavailable, _):
      String(localized: "Sure doesn’t have this. It may have been removed, or this server doesn’t offer it.")
    default: failure.localizedDescription
    }
  }

  private static func message(for failure: ImportFileFailure) -> String {
    switch failure {
    case .unreadable: String(localized: "The file couldn’t be opened.")
    case .notText: String(localized: "This isn’t a text file. Choose a CSV or a Sure export.")
    case .tooLarge: String(localized: "This file is too large. Sure takes up to 10 MB of CSV.")
    case .empty: String(localized: "This file has nothing in it.")
    }
  }

  private static func message(for error: SureAPIError, during operation: Operation) -> String? {
    switch (error, operation) {
    case (.unexpectedStatus(409), .downloading):
      return String(localized: "This export isn’t ready yet.")
    case (.unexpectedStatus(409), .importing):
      return String(localized: "Sure already holds a different upload for this file. Choose the file again to start over.")
    case (.server, .importing):
      // Documented for `POST /api/v1/imports`: uploaded, but not queued.
      return String(localized: "Sure may have kept the file without starting the import. Look under Imports, and finish it in Sure on the web.")
    default:
      return nil
    }
  }
}
