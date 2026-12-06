import Foundation
import Testing
@testable import Sure

@MainActor
@Suite("Import detail store")
struct ImportDetailStoreTests {
  private func page(_ number: Int, of total: Int, rows: [Int]) -> ImportRowPage {
    ImportRowPage(rows: rows.map(ImportFixture.row), page: number, totalPages: total, totalCount: 3)
  }

  @Test("Loading shows the import and its first page of rows")
  func load() async {
    let client = ImportsClientFake()
    client.rowPages = [1: page(1, of: 2, rows: [1, 2]), 2: page(2, of: 2, rows: [3])]
    let store = ImportDetailStore(importID: ImportFixture.id(1), client: client)
    await store.load()

    #expect(store.state == .loaded(ImportFixture.detail()))
    #expect(store.rows.map(\.number) == [1, 2])
    #expect(store.rowsTotal == 3)
    #expect(store.hasMoreRows)

    await store.loadMoreRows()
    #expect(store.rows.map(\.number) == [1, 2, 3])
    #expect(!store.hasMoreRows)
    await store.loadMoreRows()
    #expect(client.requestedRowPages == [1, 2])
  }

  @Test("Loading again refreshes the import without fetching the first rows twice")
  func reload() async {
    let client = ImportsClientFake()
    client.rowPages = [1: page(1, of: 1, rows: [1])]
    let store = ImportDetailStore(importID: ImportFixture.id(1), client: client)
    await store.load()
    client.detail = ImportFixture.detail(status: .complete)
    await store.load()

    #expect(store.state == .loaded(ImportFixture.detail(status: .complete)))
    #expect(client.requestedRowPages == [1])
  }

  @Test("An import with no rows shows none")
  func noRows() async {
    let client = ImportsClientFake()
    client.rowPages = [1: ImportRowPage(rows: [], page: 1, totalPages: 0, totalCount: 0)]
    let store = ImportDetailStore(importID: ImportFixture.id(1), client: client)
    await store.load()
    #expect(store.rows.isEmpty && store.rowsTotal == 0 && !store.hasMoreRows)
  }

  @Test("Rows that cannot be loaded say why and can be tried again")
  func rowsFailure() async {
    let client = ImportsClientFake()
    client.rowsFailure = SureAPIError.server(500)
    let store = ImportDetailStore(importID: ImportFixture.id(1), client: client)
    await store.load()
    #expect(store.rowsError == DataFailure.server.localizedDescription)
    #expect(store.rows.isEmpty)

    client.rowsFailure = nil
    client.rowPages = [1: page(1, of: 1, rows: [1])]
    await store.loadMoreRows()
    #expect(store.rowsError == nil)
    #expect(store.rows.count == 1)
  }

  @Test("An import that cannot be loaded shows the failure and asks for no rows")
  func failure() async {
    let client = ImportsClientFake()
    client.detail = nil
    let store = ImportDetailStore(importID: ImportFixture.id(1), client: client)
    await store.load()
    if case .failed(let message) = store.state { #expect(!message.isEmpty) } else { Issue.record("Expected a failure") }
    #expect(client.requestedRowPages.isEmpty)
  }
}
