import AppIntents
import Foundation

struct ScanReceiptIntent: AppIntent {
  static let title: LocalizedStringResource = "Scan Receipt"
  static let description = IntentDescription("Open the camera to save a receipt on this device.")
  static let openAppWhenRun = true
  static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

  @Dependency var launch: ReceiptScanLaunch

  @MainActor
  func perform() async throws -> some IntentResult {
    launch.requestScan()
    return .result()
  }
}

struct SureShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: ScanReceiptIntent(),
      phrases: ["Scan a receipt with \(.applicationName)", "Scan receipt in \(.applicationName)"],
      shortTitle: "Scan Receipt",
      systemImageName: "doc.viewfinder"
    )
  }
}
