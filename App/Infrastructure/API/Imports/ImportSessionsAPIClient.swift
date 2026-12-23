import Foundation

/// A Sure export sent in ordered parts: open a session, attach each part,
/// then publish. Every body is JSON, the form the contract documents beside
/// multipart.
struct ImportSessionsAPIClient {
  var transport: SureAPITransport

  private static let path = ["api", "v1", "import_sessions"]

  /// Opens a session, or gets back the one already opened under the same
  /// `clientSessionID`.
  func create(clientSessionID: String, expectedChunks: Int, destination: UploadDestination) async throws -> ImportSession {
    try Self.session(await transport.send(APIRequest<ImportSessionResponseDTO>(
      method: .post,
      pathComponents: Self.path,
      body: CreateBody(type: ImportKind.sure.rawValue, clientSessionID: clientSessionID, expectedChunks: expectedChunks),
      expectedStatusCodes: [201]
    ).forUpload(to: destination)).data)
  }

  func fetch(id: UUID, destination: UploadDestination) async throws -> ImportSession {
    try Self.session(await transport.send(APIRequest<ImportSessionResponseDTO>(
      method: .get,
      pathComponents: Self.path + [id.uuidString.lowercased()]
    ).forUpload(to: destination)).data)
  }

  /// Attaches one part. Sure treats a repeat of the same sequence, chunk
  /// identifier and content as the same upload.
  func uploadChunk(sessionID: UUID, sequence: Int, clientChunkID: String, content: String, destination: UploadDestination) async throws -> ImportSession {
    try Self.session(await transport.send(APIRequest<ImportSessionResponseDTO>(
      method: .post,
      pathComponents: Self.path + [sessionID.uuidString.lowercased(), "chunks"],
      body: ChunkBody(sequence: sequence, clientChunkID: clientChunkID, rawFileContent: content),
      expectedStatusCodes: [201]
    ).forUpload(to: destination)).data)
  }

  /// Queues the session's parts for processing, in order.
  func publish(id: UUID, destination: UploadDestination) async throws -> ImportSession {
    try Self.session(await transport.send(APIRequest<ImportSessionResponseDTO>(
      method: .post,
      pathComponents: Self.path + [id.uuidString.lowercased(), "publish"],
      expectedStatusCodes: [202]
    ).forUpload(to: destination)).data)
  }

  private static func session(_ dto: ImportSessionDTO) throws -> ImportSession {
    guard let status = ImportSession.Status(rawValue: dto.status),
          dto.chunksCount >= 0,
          dto.chunks.allSatisfy({ $0.sequence >= 1 }),
          Set(dto.chunks.map(\.sequence)).count == dto.chunks.count else {
      throw SureAPIError.decoding
    }
    return ImportSession(
      id: dto.id, status: status, expectedChunks: dto.expectedChunks,
      uploadedSequences: dto.chunks.map(\.sequence).sorted(), summary: dto.summary
    )
  }

  private struct CreateBody: Encodable {
    var type: String
    var clientSessionID: String
    var expectedChunks: Int

    enum CodingKeys: String, CodingKey {
      case type
      case clientSessionID = "client_session_id"
      case expectedChunks = "expected_chunks"
    }
  }

  private struct ChunkBody: Encodable {
    var sequence: Int
    var clientChunkID: String
    var rawFileContent: String

    enum CodingKeys: String, CodingKey {
      case sequence
      case clientChunkID = "client_chunk_id"
      case rawFileContent = "raw_file_content"
    }
  }
}
