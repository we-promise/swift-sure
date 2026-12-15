import CryptoKit
import Foundation

/// One protected folder per receipt. Publish the original and its metadata
/// together, and list the inbox without reading the images.
actor ReceiptFiles: ReceiptStorage {
  private let root: URL
  private let files: FileManager

  init(directory: URL, files: FileManager = .default) {
    root = directory.appending(path: "v1", directoryHint: .isDirectory)
    self.files = files
  }

  func list() throws -> [Receipt] {
    guard files.fileExists(atPath: root.path) else { return [] }
    let folders = try files.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
    return try folders.map { folder in
      let data = try Data(contentsOf: folder.appending(path: "receipt.json"))
      let receipt = try JSONDecoder().decode(Receipt.self, from: data)
      guard receipt.id == folder.lastPathComponent else { throw ReceiptFailure.invalidDocument }
      return receipt
    }
  }

  func save(_ data: Data, at date: Date) throws -> Receipt {
    let document = try ReceiptDocument(data)
    let id = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    let receipt = Receipt(id: id, savedAt: date, pages: document.pages, isPDF: document.isPDF)
    let destination = root.appending(path: id)
    guard !files.fileExists(atPath: destination.path) else { throw ReceiptFailure.duplicate }

    let staging = root.appending(path: ".pending")
    if files.fileExists(atPath: staging.path) { try files.removeItem(at: staging) }
    try files.createDirectory(at: staging, withIntermediateDirectories: true,
                              attributes: [.protectionKey: FileProtectionType.complete])
    defer { try? files.removeItem(at: staging) }
    try data.write(to: staging.appending(path: "original"), options: .completeFileProtection)
    try write(receipt, in: staging)
    try files.moveItem(at: staging, to: destination)
    return receipt
  }

  func original(for receipt: Receipt) throws -> Data {
    try Data(contentsOf: folder(receipt).appending(path: "original"), options: .mappedIfSafe)
  }

  func update(_ receipt: Receipt) throws {
    try write(receipt, in: folder(receipt))
  }

  func delete(_ receipt: Receipt) throws {
    try files.removeItem(at: folder(receipt))
  }

  private func folder(_ receipt: Receipt) throws -> URL {
    guard receipt.id.count == 64, receipt.id.allSatisfy(\.isHexDigit) else { throw ReceiptFailure.invalidDocument }
    return root.appending(path: receipt.id)
  }

  private func write(_ receipt: Receipt, in directory: URL) throws {
    try JSONEncoder().encode(receipt).write(to: directory.appending(path: "receipt.json"),
                                           options: [.atomic, .completeFileProtection])
  }
}
