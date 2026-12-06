import Foundation
import Testing
@testable import Sure

@MainActor
@Suite("Tags store")
struct TagsStoreTests {
  private let work = TransactionTag(id: BillFixture.id(601), name: "work")
  private let trip = TransactionTag(id: BillFixture.id(602), name: "Trip")

  @Test("Loading goes from idle to the tags by name")
  func load() async {
    let client = EnrichmentClientFake(tags: [work, trip])
    let store = TagsStore(client: client)
    #expect(store.state == .idle)
    #expect(store.tags.isEmpty)

    await store.load()
    #expect(store.state == .loaded([trip, work]))
    #expect(store.tags.map(\.name) == ["Trip", "work"])
  }

  @Test("A server with no tags loads an empty list")
  func empty() async {
    let store = TagsStore(client: EnrichmentClientFake())
    await store.load()
    #expect(store.state == .loaded([]))
  }

  @Test("A first load that fails shows the failure; a later one keeps what is shown")
  func failures() async {
    let client = EnrichmentClientFake(tags: [work])
    client.loadFailure = DataFailure.server
    let store = TagsStore(client: client)
    await store.load()
    #expect(store.state == .failed(DataFailure.server.localizedDescription))

    // A cancelled first load is not a failure: it is tried again.
    client.loadFailure = CancellationError()
    await store.load()
    #expect(store.state == .idle)

    client.loadFailure = nil
    await store.load()
    client.loadFailure = DataFailure.offline
    await store.load()
    #expect(store.tags == [work])

    store.reset()
    #expect(store.state == .idle)
  }

  @Test("A new tag joins the list in its place")
  func create() async throws {
    let client = EnrichmentClientFake(tags: [work])
    var changes: [TagChange] = []
    let store = TagsStore(client: client, didChange: { changes.append($0) })
    await store.load()

    let added = try await store.create(name: "Gifts")
    #expect(store.tags.map(\.name) == ["Gifts", "work"])
    #expect(store.tags.first?.id == added.id)
    #expect(client.writes == ["create tag Gifts"])
    // Nothing on screen carries a tag that has only just been made.
    #expect(changes.isEmpty)
  }

  @Test("A rename and a delete follow the server and tell open lists")
  func renameAndDelete() async throws {
    let client = EnrichmentClientFake(tags: [work, trip])
    var changes: [TagChange] = []
    let store = TagsStore(client: client, didChange: { changes.append($0) })
    await store.load()

    try await store.rename(work, to: "Aardvark")
    #expect(store.tags.map(\.name) == ["Aardvark", "Trip"])
    try await store.delete(trip)
    #expect(store.tags.map(\.id) == [work.id])
    #expect(changes == [.renamed(TransactionTag(id: work.id, name: "Aardvark")), .removed(trip.id)])
  }

  @Test("A refused write says why and leaves the tags as they were")
  func refused() async {
    let client = EnrichmentClientFake(tags: [work])
    var changes: [TagChange] = []
    let store = TagsStore(client: client, didChange: { changes.append($0) })
    await store.load()

    client.writeFailure = SureAPIError.validation
    await #expect(throws: TransactionEditingFailure.self) { _ = try await store.create(name: "work") }
    do {
      try await store.rename(work, to: "Trip")
      Issue.record("Expected a failure")
    } catch {
      #expect((error as? TransactionEditingFailure)?.message.contains("name") == true)
    }
    client.writeFailure = SureAPIError.forbidden
    do {
      try await store.delete(work)
      Issue.record("Expected a failure")
    } catch {
      #expect((error as? TransactionEditingFailure)?.message.contains("only read") == true)
    }
    #expect(store.tags == [work])
    #expect(changes.isEmpty)
  }
}
