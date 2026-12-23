import Foundation

enum ChatDownloadChange: Sendable {
  case renamed(UUID, String)
  case deleted(UUID)
  case refresh(UUID)

  var id: UUID {
    switch self {
    case .renamed(let id, _), .deleted(let id), .refresh(let id): id
    }
  }
}
