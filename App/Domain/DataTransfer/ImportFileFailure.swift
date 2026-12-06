/// Why a picked file could not be used.
enum ImportFileFailure: Error, Equatable, Sendable {
  case unreadable
  case notText
  case tooLarge
  case empty
}
