import Foundation

struct SyncsAPIClient {
  var transport: SureAPITransport

  /// The first page of Sure's sync history, at the largest page Sure allows,
  /// newest first, with how many syncs Sure has in all. The history only
  /// grows, so the screen shows this page and says when there is more
  /// instead of walking every page.
  func fetchRecent() async throws -> SyncHistoryPage {
    let response = try await transport.send(APIRequest<SyncCollectionDTO>(
      method: .get,
      pathComponents: ["api", "v1", "syncs"],
      queryItems: [
        URLQueryItem(name: "page", value: "1"),
        URLQueryItem(name: "per_page", value: "100")
      ]
    ))
    try response.meta.validate(requestedPage: 1, itemCount: response.data.count, first: nil)
    guard Set(response.data.map(\.id)).count == response.data.count else { throw SureAPIError.decoding }
    return SyncHistoryPage(
      syncs: try response.data.map(Self.map).sorted { $0.createdAt > $1.createdAt },
      totalCount: response.meta.totalCount
    )
  }

  /// The sync Sure started last, or nil when it has never synced.
  func fetchLatest() async throws -> SyncRecord? {
    let response = try await transport.send(APIRequest<SyncResponseDTO>(
      method: .get,
      pathComponents: ["api", "v1", "syncs", "latest"]
    ))
    return try response.data.map(Self.map)
  }

  static func map(_ dto: SyncDTO) throws -> SyncRecord {
    // An unknown status is not guessed at: it could mean failed.
    guard let status = SyncRecord.Status(rawValue: dto.status), dto.childrenCount >= 0 else {
      throw SureAPIError.decoding
    }
    let name = dto.syncable.name?.trimmingCharacters(in: .whitespacesAndNewlines)
    let message = dto.error?.message.trimmingCharacters(in: .whitespacesAndNewlines)
    return SyncRecord(
      id: dto.id,
      status: status,
      subjectName: name?.isEmpty == false ? name : nil,
      isPart: dto.parentID != nil,
      createdAt: dto.createdAt,
      startedAt: dto.syncingAt,
      finishedAt: status == .failed ? dto.failedAt ?? dto.completedAt : dto.completedAt ?? dto.failedAt,
      errorMessage: message?.isEmpty == false ? message : nil
    )
  }
}
