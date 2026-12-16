import CryptoKit
import Foundation

/// One disk format and retention policy for complete, validated server reads.
actor ServerReadCache {
  struct Entry: Codable, Sendable {
    var version = 1
    var fetchedAt: Date
    var payload: Data
  }
  private let directory: URL
  private let maximumEntries: Int
  private let maximumBytes: Int
  private var epoch = 0

  // Only file metadata lives in memory. Atomic replacements change the
  // directory timestamp, so a different writer invalidates this order.
  private typealias FileSize = (name: String, bytes: Int)
  private var oldestFirst: [FileSize] = []
  private var indexedAt: Date?

  init(directory: URL, maximumEntries: Int = 256, maximumBytes: Int = 64 * 1_024 * 1_024) {
    self.directory = directory
    self.maximumEntries = maximumEntries
    self.maximumBytes = maximumBytes
  }

  func lease() -> Int { epoch }

  func read(scope: String, key: String) throws -> Entry? {
    let url = fileURL(scope: scope, key: key)
    guard FileManager.default.fileExists(atPath: url.path) else { return nil }
    let data = try Data(contentsOf: url)
    guard data.count <= maximumBytes,
          let entry = try? JSONDecoder().decode(Entry.self, from: data), entry.version == 1 else {
      indexedAt = nil
      try? FileManager.default.removeItem(at: url)
      return nil
    }
    return entry
  }

  func write(_ entry: Entry, scope: String, key: String, lease: Int) throws {
    guard lease == epoch else { throw CancellationError() }
    let data = try JSONEncoder().encode(entry)
    guard data.count <= maximumBytes else { throw DataFailure.persistence }
    let url = fileURL(scope: scope, key: key)
    let reuseOrder = indexedAt != nil && indexedAt == directoryModificationDate()
    // Any failure after this point forces a fresh inventory on the next write.
    indexedAt = nil
    try ProtectedLocalFileWriter().write(data, to: url)
    if !reuseOrder { oldestFirst = try filesByAge() }
    let name = url.lastPathComponent
    oldestFirst.removeAll { $0.name == name }
    oldestFirst.append((name, data.count))
    try prune()
    indexedAt = directoryModificationDate()
  }

  /// Read-modify-write stays on this actor so simultaneous acknowledgments cannot
  /// restore each other's removed insights in the downloaded feed.
  func updatePayload(scope: String, key: String, lease: Int,
                     transform: @Sendable (Data) throws -> Data) throws {
    guard lease == epoch else { throw CancellationError() }
    guard var entry = try read(scope: scope, key: key) else { return }
    entry.payload = try transform(entry.payload)
    try write(entry, scope: scope, key: key, lease: lease)
  }

  func removeAll() throws {
    // In-flight reads hold the previous lease and cannot recreate erased data.
    epoch &+= 1
    oldestFirst = []
    indexedAt = nil
    if FileManager.default.fileExists(atPath: directory.path) {
      try FileManager.default.removeItem(at: directory)
    }
  }

  func migrateLegacySnapshot(at url: URL, server: URL, identity: String, lease: Int) throws {
    guard lease == epoch else { throw CancellationError() }
    guard FileManager.default.fileExists(atPath: url.path) else { return }
    let data = try Data(contentsOf: url)
    let snapshot = try FinanceDataSnapshotCodec().decode(data)
    guard snapshot.serverURL == server, snapshot.connectionIdentity == identity,
          let date = snapshot.lastUpdated else { return }
    let scope = server.absoluteString + "\n" + identity
    // Legacy snapshots did not record query completeness. Their transactions may
    // hydrate a preview, but must never satisfy an exact transaction-window read.
    for key in ["balance-sheet", "accounts", "budgets", "insights", "legacy-preview"] {
      if try read(scope: scope, key: key) == nil {
        try write(Entry(fetchedAt: date, payload: data), scope: scope, key: key, lease: epoch)
      }
    }
    try FileManager.default.removeItem(at: url)
  }

  func removeLegacyFiles(_ urls: [URL]) throws {
    for url in urls where FileManager.default.fileExists(atPath: url.path) {
      try FileManager.default.removeItem(at: url)
    }
  }

  private func fileURL(scope: String, key: String) -> URL {
    let digest = SHA256.hash(data: Data((scope + "\n" + key).utf8))
      .map { String(format: "%02x", $0) }.joined()
    return directory.appendingPathComponent(digest)
  }

  private func directoryModificationDate() -> Date? {
    let attributes = try? FileManager.default.attributesOfItem(atPath: directory.path)
    return attributes?[.modificationDate] as? Date
  }

  private func filesByAge() throws -> [FileSize] {
    let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
    let files = try FileManager.default.contentsOfDirectory(
      at: directory, includingPropertiesForKeys: Array(keys)
    )
    return try files.map { url in
      let values = try url.resourceValues(forKeys: keys)
      return (file: (url.lastPathComponent, values.fileSize ?? 0), date: values.contentModificationDate ?? .distantPast)
    }.sorted { $0.date < $1.date }.map(\.file)
  }

  private func prune() throws {
    var bytes = oldestFirst.reduce(0) { $0 + $1.bytes }
    var removed = 0
    for file in oldestFirst {
      guard oldestFirst.count - removed > maximumEntries || bytes > maximumBytes else { break }
      try FileManager.default.removeItem(at: directory.appendingPathComponent(file.name))
      bytes -= file.bytes
      removed += 1
    }
    oldestFirst.removeFirst(removed)
  }
}
