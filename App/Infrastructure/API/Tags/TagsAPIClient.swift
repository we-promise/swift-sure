import Foundation

struct TagsAPIClient {
  var transport: SureAPITransport

  /// Every tag. The pinned contract returns them in one unpaginated array.
  func fetchAll() async throws -> [TransactionTag] {
    try await transport.send(APIRequest<[TagDetailDTO]>(
      method: .get,
      pathComponents: ["api", "v1", "tags"]
    ))
    .map(Self.map)
  }

  func create(name: String) async throws -> TransactionTag {
    Self.map(try await transport.send(APIRequest<TagDetailDTO>(
      method: .post,
      pathComponents: ["api", "v1", "tags"],
      body: TagWriteDTO(tag: .init(name: name)),
      expectedStatusCodes: [201]
    )))
  }

  func rename(id: UUID, name: String) async throws -> TransactionTag {
    Self.map(try await transport.send(APIRequest<TagDetailDTO>(
      method: .patch,
      pathComponents: ["api", "v1", "tags", id.uuidString.lowercased()],
      body: TagWriteDTO(tag: .init(name: name))
    )))
  }

  func delete(id: UUID) async throws {
    try await transport.send(APIRequest<Void>(
      method: .delete,
      pathComponents: ["api", "v1", "tags", id.uuidString.lowercased()]
    ))
  }

  private static func map(_ dto: TagDetailDTO) -> TransactionTag {
    TransactionTag(id: dto.id, name: dto.name)
  }
}
