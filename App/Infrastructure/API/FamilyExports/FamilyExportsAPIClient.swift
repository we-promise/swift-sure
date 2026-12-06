import Foundation
import SureKit

/// Sure's full data exports: ask for one, list them, see how one is doing,
/// and fetch the finished file.
struct FamilyExportsAPIClient {
  var transport: SureAPITransport
  /// The same connection, over a transport that hands a redirect back
  /// instead of following it (`RedirectLocationHTTPDataTransport`).
  var redirects: SureAPITransport
  /// Fetches the file from where Sure pointed. Still behind the access gate.
  var files: any HTTPDataTransport
  var fileTimeout: TimeInterval = 300

  private static let path = ["api", "v1", "family_exports"]

  /// Every export, across every page.
  func fetchAll() async throws -> [DataExport] {
    var exports: [DataExport] = []
    var first: PaginationDTO?
    var page = 1
    while true {
      try Task.checkCancellation()
      let response = try await transport.send(APIRequest<FamilyExportCollectionDTO>(
        method: .get,
        pathComponents: Self.path,
        queryItems: [
          URLQueryItem(name: "page", value: String(page)),
          URLQueryItem(name: "per_page", value: "100")
        ]
      ))
      try Self.validate(response.meta, requestedPage: page, itemCount: response.data.count, first: first)
      first = first ?? response.meta
      exports += try response.data.map(Self.export)
      guard page < response.meta.totalPages else { break }
      page += 1
    }
    guard Set(exports.map(\.id)).count == exports.count else { throw SureAPIError.decoding }
    return exports
  }

  func fetch(id: UUID) async throws -> DataExport {
    try Self.export(await transport.send(APIRequest<FamilyExportResponseDTO>(
      method: .get,
      pathComponents: Self.path + [id.uuidString.lowercased()]
    )).data)
  }

  /// Asks Sure to prepare a new export. It takes no parameters.
  func request() async throws -> DataExport {
    try Self.export(await transport.send(APIRequest<FamilyExportResponseDTO>(
      method: .post,
      pathComponents: Self.path,
      expectedStatusCodes: [202]
    )).data)
  }

  /// The finished file. Sure answers with a redirect; the file is then
  /// fetched from there without the credentials that were sent to Sure.
  /// HTTP 409 means the export is not ready.
  func download(id: UUID) async throws -> Data {
    let redirect = try await redirects.send(APIRequest<RedirectLocationDTO>(
      method: .get,
      pathComponents: Self.path + [id.uuidString.lowercased(), "download"],
      expectedStatusCodes: [302]
    ))
    guard let text = redirect.location, !text.isEmpty, let url = URL(string: text) else {
      throw SureAPIError.invalidResponse
    }
    var request = URLRequest(url: url)
    request.httpMethod = HTTPMethod.get.rawValue
    request.timeoutInterval = fileTimeout

    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await files.data(for: request)
    } catch is CancellationError {
      throw CancellationError()
    } catch let error as URLError where error.code == .cancelled {
      throw CancellationError()
    } catch let error as BackendAccessError {
      throw error
    } catch {
      throw SureAPIError.transport
    }
    try Task.checkCancellation()
    guard let http = response as? HTTPURLResponse else { throw SureAPIError.invalidResponse }
    switch http.statusCode {
    case 200: return data
    case 404: throw SureAPIError.notFound
    case 500...599: throw SureAPIError.server(http.statusCode)
    default: throw SureAPIError.unexpectedStatus(http.statusCode)
    }
  }

  /// As `PaginationDTO.validate`, except that an empty list may report no
  /// pages as well as one.
  private static func validate(_ meta: PaginationDTO, requestedPage: Int, itemCount: Int, first: PaginationDTO?) throws {
    if meta.totalCount == 0, meta.totalPages == 0 {
      guard meta.page == requestedPage, requestedPage == 1, itemCount == 0, meta.perPage > 0 else {
        throw SureAPIError.decoding
      }
      return
    }
    try meta.validate(requestedPage: requestedPage, itemCount: itemCount, first: first)
  }

  private static func export(_ dto: FamilyExportDTO) throws -> DataExport {
    guard let status = DataExport.Status(rawValue: dto.status), (dto.file.byteSize ?? 0) >= 0 else {
      throw SureAPIError.decoding
    }
    return DataExport(
      id: dto.id, status: status, filename: dto.filename, isDownloadable: dto.downloadable,
      byteSize: dto.file.byteSize, createdAt: dto.createdAt, updatedAt: dto.updatedAt
    )
  }
}
