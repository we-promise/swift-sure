import Foundation
import Testing
@testable import Sure

@Suite("Wallet without a Sure server")
struct WalletOnlyAccessTests {
  @Test("It is closed until opened, and stays open")
  func opens() throws {
    let name = "wallet-only-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }

    #expect(!WalletOnlyAccess(defaults: defaults).isOpen)
    WalletOnlyAccess(defaults: defaults).open()
    #expect(WalletOnlyAccess(defaults: defaults).isOpen)
  }
}
