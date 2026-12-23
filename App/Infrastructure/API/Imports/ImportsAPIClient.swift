import Foundation

/// Sure's imports: the list, one import and its rows, a check of a file
/// before it is sent, and the upload itself.
struct ImportsAPIClient {
  var transport: SureAPITransport

  private static let path = ["api", "v1", "imports"]

  /// Every import, newest first as Sure sends them, across every page.
  func fetchAll() async throws -> [ImportRecord] {
    var records: [ImportRecord] = []
    var first: CurrentPagePaginationDTO?
    var page = 1
    while true {
      try Task.checkCancellation()
      let response = try await transport.send(APIRequest<ImportCollectionDTO>(
        method: .get,
        pathComponents: Self.path,
        queryItems: [
          URLQueryItem(name: "page", value: String(page)),
          URLQueryItem(name: "per_page", value: "100")
        ]
      ))
      try response.meta.validate(requestedPage: page, itemCount: response.data.count, first: first)
      first = first ?? response.meta
      records += try response.data.map(Self.record)
      guard page < response.meta.totalPages else { break }
      page += 1
    }
    guard Set(records.map(\.id)).count == records.count else { throw SureAPIError.decoding }
    return records
  }

  func fetch(id: UUID) async throws -> ImportDetail {
    try Self.detail(await transport.send(APIRequest<ImportResponseDTO>(
      method: .get,
      pathComponents: Self.path + [id.uuidString.lowercased()]
    )).data)
  }

  /// One page of an import's rows, a hundred at a time.
  func fetchRows(id: UUID, page: Int) async throws -> ImportRowPage {
    let response = try await transport.send(APIRequest<ImportRowDiagnosticCollectionDTO>(
      method: .get,
      pathComponents: Self.path + [id.uuidString.lowercased(), "rows"],
      queryItems: [
        URLQueryItem(name: "page", value: String(page)),
        URLQueryItem(name: "per_page", value: "100")
      ]
    ))
    try response.meta.validate(requestedPage: page, itemCount: response.data.count, first: nil)
    return ImportRowPage(
      rows: try response.data.map { row in
        guard row.rowNumber >= 1 else { throw SureAPIError.decoding }
        return ImportRow(
          id: row.id, number: row.rowNumber, isValid: row.valid, errors: row.errors,
          date: row.fields.date, name: row.fields.name, amount: row.fields.amount,
          currency: row.fields.currency, account: row.fields.account, category: row.fields.category
        )
      },
      page: page,
      totalPages: response.meta.totalPages,
      totalCount: response.meta.totalCount
    )
  }

  /// Asks Sure what it makes of a file. Nothing is saved by asking.
  func preflight(_ draft: ImportDraft, destination: UploadDestination) async throws -> ImportCheck {
    let data = try await transport.send(APIRequest<ImportPreflightResponseDTO>(
      method: .post,
      pathComponents: Self.path + ["preflight"],
      body: ImportRequestDTO(draft, publish: false)
    ).forUpload(to: destination)).data
    guard data.stats.rowsCount >= 0 else { throw SureAPIError.decoding }
    return ImportCheck(
      isValid: data.valid,
      rowsCount: data.stats.rowsCount,
      validRowsCount: data.stats.validRowsCount,
      invalidRowsCount: data.stats.invalidRowsCount,
      headers: data.headers ?? [],
      requiredHeaders: data.requiredHeaders ?? [],
      missingRequiredHeaders: data.missingRequiredHeaders ?? [],
      problems: data.errors.map { ImportCheck.Problem(code: $0.code, message: $0.message) },
      warnings: data.warnings
    )
  }

  /// Uploads the file and asks Sure to start importing it at once.
  func create(_ draft: ImportDraft, destination: UploadDestination) async throws -> ImportDetail {
    try Self.detail(await transport.send(APIRequest<ImportResponseDTO>(
      method: .post,
      pathComponents: Self.path,
      body: ImportRequestDTO(draft, publish: true),
      expectedStatusCodes: [201]
    ).forUpload(to: destination)).data)
  }

  private static func record(_ dto: ImportSummaryDTO) throws -> ImportRecord {
    guard let status = ImportRecord.Status(rawValue: dto.status), (dto.rowsCount ?? 0) >= 0 else {
      throw SureAPIError.decoding
    }
    return ImportRecord(
      id: dto.id, typeName: dto.type, status: status, createdAt: dto.createdAt, updatedAt: dto.updatedAt,
      accountID: dto.accountID, rowsCount: dto.rowsCount, error: dto.error,
      isUploaded: dto.statusDetail.uploaded, isConfigured: dto.statusDetail.configured,
      isTerminal: dto.statusDetail.terminal
    )
  }

  private static func detail(_ dto: ImportDetailDTO) throws -> ImportDetail {
    let stats = dto.stats
    guard let status = ImportRecord.Status(rawValue: dto.status),
          [stats.rowsCount, stats.validRowsCount, stats.invalidRowsCount, stats.mappingsCount,
           stats.unassignedMappingsCount].allSatisfy({ $0 >= 0 }) else {
      throw SureAPIError.decoding
    }
    return ImportDetail(
      record: ImportRecord(
        id: dto.id, typeName: dto.type, status: status, createdAt: dto.createdAt, updatedAt: dto.updatedAt,
        accountID: dto.accountID, rowsCount: stats.rowsCount, error: dto.error,
        isUploaded: dto.statusDetail.uploaded, isConfigured: dto.statusDetail.configured,
        isTerminal: dto.statusDetail.terminal
      ),
      isCleaned: dto.statusDetail.cleaned,
      isPublishable: dto.statusDetail.publishable,
      isRevertable: dto.statusDetail.revertable,
      stats: ImportDetail.Stats(
        rows: stats.rowsCount, validRows: stats.validRowsCount, invalidRows: stats.invalidRowsCount,
        mappings: stats.mappingsCount, unassignedMappings: stats.unassignedMappingsCount
      )
    )
  }
}
