import Testing
@testable import Sure

@MainActor
@Suite
struct ReceiptScanLaunchTests {
  @Test func onlyTheFirstActivationUsesThePreference() {
    let launch = ReceiptScanLaunch()
    #expect(launch.takeRequest(automatic: true, blocked: false))
    #expect(!launch.takeRequest(automatic: true, blocked: false))
  }

  @Test func enablingDuringASessionWaitsForTheNextLaunch() {
    let launch = ReceiptScanLaunch()
    #expect(!launch.takeRequest(automatic: false, blocked: false))
    #expect(!launch.takeRequest(automatic: true, blocked: false))
  }

  @Test func setupAndExistingPresentationsConsumeRequests() {
    let launch = ReceiptScanLaunch()
    launch.requestScan()
    #expect(!launch.takeRequest(automatic: true, blocked: true))
    #expect(!launch.takeRequest(automatic: true, blocked: false))
  }

  @Test func shortcutWorksWhenThePreferenceIsOffAndCoalescesWithLaunch() async throws {
    let launch = ReceiptScanLaunch()
    let intent = ScanReceiptIntent()
    intent.launch = launch
    _ = try await intent.perform()
    #expect(launch.takeRequest(automatic: true, blocked: false))
    #expect(!launch.takeRequest(automatic: true, blocked: false))
    _ = try await intent.perform()
    #expect(launch.takeRequest(automatic: false, blocked: false))
    #expect(!launch.takeRequest(automatic: false, blocked: false))
  }
}
