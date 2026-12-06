import Foundation
import Observation

/// One import and its rows, a page at a time.
@MainActor
@Observable
final class ImportDetailStore {
  enum State: Equatable {
    case idle
    case loading
    case loaded(ImportDetail)
    case failed(String)
  }

  private(set) var state: State = .idle
  private(set) var rows: [ImportRow] = []
  /// How many rows Sure holds for this import. Nil until the first page arrives.
  private(set) var rowsTotal: Int?
  private(set) var isLoadingRows = false
  /// Why the rows, or the next page of them, could not be loaded.
  private(set) var rowsError: String?

  let importID: UUID
  private let client: any ImportsClient
  private var loadedPages = 0
  private var totalPages = 0

  init(importID: UUID, client: any ImportsClient) {
    self.importID = importID
    self.client = client
  }

  var hasMoreRows: Bool { loadedPages < totalPages }

  func load() async {
    let previous: ImportDetail? = if case .loaded(let detail) = state { detail } else { nil }
    if previous == nil { state = .loading }
    do {
      state = .loaded(try await client.fetchImport(id: importID))
    } catch {
      let failure = DataTransferFailure(error, during: .reading)
      if failure.isCancellation {
        if previous == nil { state = .idle }
      } else if previous == nil {
        state = .failed(failure.message)
      }
      return
    }
    if loadedPages == 0 { await loadMoreRows() }
  }

  /// Loads the next page of rows and adds it under the ones already shown.
  func loadMoreRows() async {
    guard !isLoadingRows, loadedPages == 0 || hasMoreRows else { return }
    isLoadingRows = true
    defer { isLoadingRows = false }
    rowsError = nil
    do {
      let page = try await client.fetchImportRows(id: importID, page: loadedPages + 1)
      let known = Set(rows.map(\.id))
      rows += page.rows.filter { !known.contains($0.id) }
      loadedPages = page.page
      totalPages = page.totalPages
      rowsTotal = page.totalCount
    } catch {
      let failure = DataTransferFailure(error, during: .reading)
      if !failure.isCancellation { rowsError = failure.message }
    }
  }
}
