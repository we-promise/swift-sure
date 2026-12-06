import Foundation
import Observation

/// The tags on the Sure server: the list, and adding, renaming and deleting.
@MainActor
@Observable
final class TagsStore {
  enum State: Equatable {
    case idle
    case loading
    case loaded([TransactionTag])
    case failed(String)
  }

  private(set) var state: State = .idle
  private let client: any TagsClient
  private let didChange: (TagChange) -> Void
  private var generation = 0

  init(client: any TagsClient, didChange: @escaping (TagChange) -> Void = { _ in }) {
    self.client = client
    self.didChange = didChange
  }

  /// Every tag, by name. Empty until loaded.
  var tags: [TransactionTag] {
    if case .loaded(let tags) = state { return tags }
    return []
  }

  /// Forgets everything, for when the Sure session changes.
  func reset() {
    generation &+= 1
    state = .idle
  }

  func load() async {
    let request = generation
    let hadTags = if case .loaded = state { true } else { false }
    if !hadTags { state = .loading }
    do {
      let loaded = try await client.fetchTags()
      guard request == generation else { return }
      state = .loaded(Self.sorted(loaded))
    } catch {
      guard request == generation else { return }
      let failure = DataFailure(error)
      if failure == .cancelled {
        if !hadTags { state = .idle }
      } else if !hadTags {
        // A failed refresh keeps the tags already shown.
        state = .failed(failure.localizedDescription)
      }
    }
  }

  // Every write throws a `TransactionEditingFailure`.
  func create(name: String) async throws -> TransactionTag {
    let tag = try await write { try await client.createTag(name: name) }
    state = .loaded(Self.sorted(tags.filter { $0.id != tag.id } + [tag]))
    return tag
  }

  func rename(_ tag: TransactionTag, to name: String) async throws {
    let renamed = try await write { try await client.renameTag(id: tag.id, name: name) }
    state = .loaded(Self.sorted(tags.filter { $0.id != renamed.id } + [renamed]))
    didChange(.renamed(renamed))
  }

  func delete(_ tag: TransactionTag) async throws {
    try await write { try await client.deleteTag(id: tag.id) }
    state = .loaded(tags.filter { $0.id != tag.id })
    didChange(.removed(tag.id))
  }

  private func write<Value>(_ call: () async throws -> Value) async throws -> Value {
    let request = generation
    let value: Value
    do {
      value = try await call()
    } catch {
      throw TransactionEditingFailure.naming(error)
    }
    // The answer belongs to the session that asked.
    guard request == generation else { throw TransactionEditingFailure(CancellationError()) }
    return value
  }

  private static func sorted(_ tags: [TransactionTag]) -> [TransactionTag] {
    tags.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
  }
}

extension TransactionEditingFailure {
  /// For a write that only sends a name: a refusal is about the name.
  static func naming(_ error: any Error) -> TransactionEditingFailure {
    var failure = (error as? TransactionEditingFailure) ?? TransactionEditingFailure(error)
    if DataFailure(error) == .validation {
      failure.message = String(localized: "Sure did not accept that name. It may already be in use.")
    }
    return failure
  }
}
