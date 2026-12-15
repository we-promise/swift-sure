import Foundation
import Testing
@testable import Sure

@Suite("Server read cache eviction")
struct ServerReadCacheTests {
  private let directory = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  private let entry = ServerReadCache.Entry(fetchedAt: Date(timeIntervalSince1970: 1_700_000_000), payload: Data())

  @Test("Rewriting a key moves it to the end of the shared eviction order")
  func replace() async throws {
    defer { try? FileManager.default.removeItem(at: directory) }
    let cache = ServerReadCache(directory: directory, maximumEntries: 2)
    let lease = await cache.lease()
    try await cache.write(entry, scope: "a", key: "one", lease: lease)
    try await cache.write(entry, scope: "b", key: "one", lease: lease)
    try await cache.write(entry, scope: "a", key: "one", lease: lease)
    try await cache.write(entry, scope: "b", key: "two", lease: lease)
    #expect(try await cache.read(scope: "a", key: "one") != nil)
    #expect(try await cache.read(scope: "b", key: "one") == nil)
    #expect(try await cache.read(scope: "b", key: "two") != nil)
  }

  @Test("Byte limits include existing files and the replacement size")
  func byteLimit() async throws {
    defer { try? FileManager.default.removeItem(at: directory) }
    let bytes = try JSONEncoder().encode(entry).count
    let first = ServerReadCache(directory: directory, maximumBytes: 3 * bytes)
    let lease = await first.lease()
    for key in ["one", "two", "three"] {
      try await first.write(entry, scope: "a", key: key, lease: lease)
    }
    let reopened = ServerReadCache(directory: directory, maximumBytes: 3 * bytes)
    var larger = entry
    larger.payload = Data(repeating: 0, count: bytes)
    try await reopened.write(larger, scope: "a", key: "three", lease: await reopened.lease())
    #expect(try await reopened.read(scope: "a", key: "three")?.payload == larger.payload)
    #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).count == 1)
    try await reopened.write(entry, scope: "a", key: "three", lease: await reopened.lease())
    try await reopened.write(entry, scope: "a", key: "four", lease: await reopened.lease())
    #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).count == 2)
  }

  @Test("The cache rebuilds its order after another writer or logout")
  func rebuild() async throws {
    defer { try? FileManager.default.removeItem(at: directory) }
    let cache = ServerReadCache(directory: directory, maximumEntries: 2)
    let other = ServerReadCache(directory: directory, maximumEntries: 2)
    let lease = await cache.lease()
    try await cache.write(entry, scope: "a", key: "one", lease: lease)
    try await other.write(entry, scope: "a", key: "two", lease: await other.lease())
    try FileManager.default.setAttributes([.modificationDate: entry.fetchedAt], ofItemAtPath: directory.path)
    try await cache.write(entry, scope: "a", key: "three", lease: lease)
    #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).count == 2)
    try await cache.removeAll()
    let next = await cache.lease()
    try await cache.write(entry, scope: "b", key: "new", lease: next)
    #expect(try await cache.read(scope: "b", key: "new") != nil)
    #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).count == 1)
  }
}
