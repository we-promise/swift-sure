import Foundation

/// The answer to every `/api/v1/import_sessions` call. The free-form `error`
/// objects are not read: the status says whether it failed.
struct ImportSessionResponseDTO: Decodable {
  var data: ImportSessionDTO
}

struct ImportSessionDTO: Decodable {
  var id: UUID
  var type: String
  var status: String
  var clientSessionID: String?
  var expectedChunks: Int?
  var chunksCount: Int
  var summary: [String: [String: Int]]
  var chunks: [ChunkDTO]

  struct ChunkDTO: Decodable {
    var id: UUID
    var sequence: Int
    var clientChunkID: String?
    var status: String
    var rowsCount: Int

    enum CodingKeys: String, CodingKey {
      case id, sequence, status
      case clientChunkID = "client_chunk_id"
      case rowsCount = "rows_count"
    }
  }

  enum CodingKeys: String, CodingKey {
    case id, type, status, summary, chunks
    case clientSessionID = "client_session_id"
    case expectedChunks = "expected_chunks"
    case chunksCount = "chunks_count"
  }
}
