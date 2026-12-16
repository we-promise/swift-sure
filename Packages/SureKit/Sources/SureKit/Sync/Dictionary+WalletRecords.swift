import Foundation

extension Dictionary where Key == UUID {
  /// Order Wallet changes by source ID. Sorting indices avoids moving whole
  /// records on each swap, and UUIDs compare in canonical string order.
  public func valuesSortedByUUID() -> [Value] {
    indices.sorted { keys[$0] < keys[$1] }.map { values[$0] }
  }
}
