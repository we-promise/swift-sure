import SwiftUI

/// The importing screen played with made-up numbers, so its look can be
/// judged on a phone before setup is wired in. Opened from Diagnostics.
struct SetupImportPreview: View {
  var close: () -> Void
  @State private var settled = 0

  private static let counts: [(SetupImportItem.Kind, Int)] = [
    (.accounts, 4), (.transactions, 1_280), (.budgets, 9), (.wallet, 212)
  ]

  var body: some View {
    SetupImportView(items: items, proceed: close)
      .task {
        while settled < Self.counts.count {
          try? await Task.sleep(for: .seconds(2.5))
          if Task.isCancelled { return }
          settled += 1
        }
      }
  }

  private var items: [SetupImportItem] {
    Self.counts.enumerated().map { index, entry in
      let state: SetupImportItem.State = index < settled
        ? .done(count: entry.1)
        : index == settled ? .working : .waiting
      return SetupImportItem(kind: entry.0, state: state)
    }
  }
}
