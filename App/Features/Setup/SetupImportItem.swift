import Foundation

/// One thing being brought in during setup, and how far it has got.
struct SetupImportItem: Identifiable, Equatable, Sendable {
  enum Kind: String, Sendable { case accounts, transactions, budgets, wallet }

  enum State: Equatable, Sendable {
    case waiting
    case working
    /// This pass ended before the server confirmed the import.
    case pending
    /// Finished, with how many were brought in when that is known.
    case done(count: Int?)
    case failed
  }

  var kind: Kind
  var state: State
  /// Why it failed, when that is known.
  var note: String? = nil

  var id: Kind { kind }

  var isSettled: Bool {
    switch state {
    case .done, .failed: true
    case .waiting, .working, .pending: false
    }
  }
}

extension [SetupImportItem] {
  /// How much of the import has settled, from 0 to 1.
  var fractionSettled: Double {
    isEmpty ? 1 : Double(count(where: \.isSettled)) / Double(count)
  }

  var isFinished: Bool { allSatisfy(\.isSettled) }
}
