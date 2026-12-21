import SwiftUI

struct ReceiptImage: View {
  let store: ReceiptStore
  let receipt: Receipt
  var page = 0
  let pixels: Int
  @State private var image: CGImage?
  @State private var failed = false
  @Environment(\.hidesAmounts) private var hidden

  var body: some View {
    Group {
      if hidden {
        Label("Receipt hidden", systemImage: "eye.slash")
          .labelStyle(.iconOnly)
          .foregroundStyle(SureTheme.muted)
      } else if let image {
        Image(decorative: image, scale: 1)
          .resizable()
          .scaledToFit()
          .accessibilityLabel("Receipt page \(page + 1) of \(receipt.pages)")
      } else if failed {
        Label("Could not open receipt", systemImage: "exclamationmark.triangle")
          .labelStyle(.iconOnly)
          .foregroundStyle(SureTheme.negative)
      } else {
        LoadingLines(count: 1, label: "Opening receipt")
      }
    }
    .task(id: hidden) {
      guard !hidden else { image = nil; return }
      do {
        image = try await store.preview(receipt, page: page, pixels: pixels)
      } catch {
        if !Task.isCancelled { failed = true }
      }
    }
  }
}
