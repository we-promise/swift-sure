import Foundation

@MainActor
final class TransactionHistoryStoreFactory {
  var client: any TransactionHistoryClient
  private let diagnostics: (any DiagnosticsLogging)?
  private let diagnosticSource: DiagnosticTransactionSource
  var isOffline: () -> Bool
  var calendar: Calendar
  var now: () -> Date

  init(
    client: any TransactionHistoryClient,
    diagnostics: (any DiagnosticsLogging)? = nil,
    diagnosticSource: DiagnosticTransactionSource = .sure,
    isOffline: @escaping () -> Bool = { false },
    calendar: Calendar,
    now: @escaping () -> Date
  ) {
    self.client = client
    self.diagnostics = diagnostics
    self.diagnosticSource = diagnosticSource
    self.isOffline = isOffline
    self.calendar = calendar
    self.now = now
  }

  private var stores: [WeakStore] = []

  func invalidateStores() {
    stores.forEach { $0.value?.invalidate() }
    stores = []
  }

  /// Passes a write on to every list that is still open.
  func apply(_ change: TransactionChange) {
    stores.forEach { $0.value?.apply(change) }
  }

  /// Loads every open list again, after Sure was unreachable.
  func reloadStores() async {
    stores.removeAll { $0.value == nil }
    for store in stores.compactMap(\.value) where store.state == .loaded {
      await store.load()
    }
  }

  /// Passes a tag's rename or removal on to every list that is still open.
  func apply(_ change: TagChange) {
    stores.forEach { $0.value?.apply(change) }
  }

  private struct WeakStore {
    weak var value: TransactionHistoryStore?
  }

  func makeStore(for scope: TransactionHistoryScope) -> TransactionHistoryStore {
    let store = TransactionHistoryStore(
      scope: scope,
      client: client,
      diagnostics: diagnostics,
      diagnosticSource: diagnosticSource,
      isOffline: isOffline,
      calendar: calendar,
      now: now
    )
    stores.removeAll { $0.value == nil }
    stores.append(WeakStore(value: store))
    return store
  }
}
