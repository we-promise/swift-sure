import SwiftUI

/// One launch decision per process, including launches from Shortcuts.
@MainActor
@Observable
final class ReceiptScanLaunch {
  static let storageKey = "openReceiptCameraOnLaunch"
  private var firstActivation = true
  private(set) var shortcutPending = false

  func requestScan() {
    shortcutPending = true
  }

  func takeRequest(automatic: Bool, blocked: Bool) -> Bool {
    defer {
      firstActivation = false
      shortcutPending = false
    }
    return !blocked && (shortcutPending || (firstActivation && automatic))
  }
}

extension EnvironmentValues {
  @Entry var receiptScanLaunch: ReceiptScanLaunch?
  @Entry var presentsReceiptScanner: Binding<Bool> = .constant(false)
}

struct ReceiptScanPresentation: ViewModifier {
  @Binding var selection: AppSection
  var blocked: () -> Bool
  @Environment(\.receiptScanLaunch) private var launch
  @Environment(\.receiptStore) private var store
  @Environment(\.scenePhase) private var phase
  @AppStorage(ReceiptScanLaunch.storageKey) private var automatic = false
  @State private var scanning = false

  func body(content: Content) -> some View {
    content
      .environment(\.presentsReceiptScanner, $scanning)
      .fullScreenCover(isPresented: $scanning) {
        if let store { ReceiptScanView(store: store) }
      }
      .onChange(of: phase, initial: true) { presentIfRequested() }
      .onChange(of: launch?.shortcutPending) { presentIfRequested() }
  }

  private func presentIfRequested() {
    guard phase == .active, let launch, let store else { return }
    guard launch.takeRequest(automatic: automatic, blocked: scanning || store.isSaving || blocked()) else { return }
    selection = .home
    scanning = true
  }
}
