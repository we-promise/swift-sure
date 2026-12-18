import AppIntents
import SwiftUI

@main
struct AppDefinition: App {
  private let root = ApplicationRoot()

  init() {
    SureTheme.applyBarFonts()
    let launch = root.receiptScanLaunch
    AppDependencyManager.shared.add(dependency: launch)
  }

  @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

  var body: some Scene {
    WindowGroup {
      // Unit test hosts must not construct live services as a side effect of launch.
      if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil || NSClassFromString("XCTestCase") != nil {
        Color.clear
      } else {
        ApplicationView(assembly: root.assembly) { notifications, gate in
          appDelegate.notificationEventHandler = notifications
          appDelegate.canReceiveBackendNotifications = { gate.isAllowed }
        }
        .environment(\.receiptScanLaunch, root.receiptScanLaunch)
      }
    }
  }
}

@MainActor
private final class ApplicationRoot {
  // Resolve on the first window launch and reuse the same connection in later windows.
  let receiptScanLaunch = ReceiptScanLaunch()
  lazy var assembly = ApplicationAssembly()
}
