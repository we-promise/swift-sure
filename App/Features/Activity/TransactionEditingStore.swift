import Foundation
import Observation

/// Adds, edits, deletes and re-files transactions on the Sure server, and
/// tells the rest of the app what changed.
@MainActor
@Observable
final class TransactionEditingStore {
  /// Every category, by name. Empty until loaded.
  private(set) var categories: [TransactionCategory] = []

  private let client: any TransactionEditingClient
  private let accountsProvider: () -> [FinanceAccount]
  private let didChange: (TransactionChange) -> Void

  init(
    client: any TransactionEditingClient,
    accounts: @escaping () -> [FinanceAccount],
    didChange: @escaping (TransactionChange) -> Void
  ) {
    self.client = client
    accountsProvider = accounts
    self.didChange = didChange
  }

  /// The accounts a new transaction can go in, by name.
  var accounts: [FinanceAccount] {
    accountsProvider().sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
  }

  /// A failure leaves the list as it was and is tried again on the next ask.
  func loadCategories() async {
    guard let loaded = try? await client.fetchCategories() else { return }
    categories = loaded.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
  }

  // Every write throws a `TransactionEditingFailure`.
  func create(_ draft: TransactionDraft, accountID: UUID) async throws -> FinanceTransaction {
    try await saved { try await client.createTransaction(draft, accountID: accountID) }
  }

  func update(id: UUID, _ draft: TransactionDraft) async throws -> FinanceTransaction {
    try await saved { try await client.updateTransaction(id: id, draft) }
  }

  func setCategory(_ category: TransactionCategory, for transaction: FinanceTransaction) async throws -> FinanceTransaction {
    guard transaction.detail.categoryID != category.id else { return transaction }
    return try await saved { try await client.setTransactionCategory(id: transaction.id, categoryID: category.id) }
  }

  func delete(id: UUID) async throws {
    do {
      try await client.deleteTransaction(id: id)
    } catch {
      throw TransactionEditingFailure(error)
    }
    didChange(.deleted(id))
  }

  private func saved(_ write: () async throws -> FinanceTransaction) async throws -> FinanceTransaction {
    let transaction: FinanceTransaction
    do {
      transaction = try await write()
    } catch {
      throw TransactionEditingFailure(error)
    }
    didChange(.saved(transaction))
    return transaction
  }
}

/// Why a change did not go through, in words for the person.
struct TransactionEditingFailure: Error, Equatable {
  var message: String
  var isCancellation = false

  init(_ error: any Error) {
    let failure = DataFailure(error)
    isCancellation = failure == .cancelled
    message = switch failure {
    case .authorization: String(localized: "This sign-in can only read. Use an API key that can also write.")
    case .offline: String(localized: "Couldn’t reach Sure. Nothing was changed.")
    case .unavailable: String(localized: "Sure no longer has this. It may have been removed elsewhere.")
    case .validation: String(localized: "Sure did not accept that. Check the amount and date.")
    default: failure.localizedDescription
    }
  }
}
