import Foundation
import Testing
@testable import Sure
import SureKit

@MainActor
@Suite("Wallet sync consent preferences")
struct UserDefaultsFinanceKitSyncPreferencesTests {
  @Test("Consent and pending withdrawal persist in an isolated preferences domain")
  func persistence() throws {
    let name = "financekit-consent-tests-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let first = UserDefaultsFinanceKitSyncPreferences(defaults: defaults) { "original" }
    defaults.set(true, forKey: "financeKitSyncConsentAcknowledged")
    #expect(first.consentAcknowledged == false)
    #expect(first.hasUnmatchedConsent)
    first.consentAcknowledged = true
    let second = UserDefaultsFinanceKitSyncPreferences(defaults: defaults) { "original" }
    #expect(second.consentAcknowledged == true)
    // Simulate termination after Keychain replacement but before lifecycle cleanup.
    let replacement = UserDefaultsFinanceKitSyncPreferences(defaults: defaults) { "replacement" }
    #expect(replacement.consentAcknowledged == false)
    #expect(replacement.hasUnmatchedConsent)
    #expect(!second.hasUnmatchedConsent)
    let signedOut = UserDefaultsFinanceKitSyncPreferences(defaults: defaults) { nil }
    #expect(signedOut.consentAcknowledged == false)
    #expect(second.consentAcknowledged == true)
    second.consentAcknowledged = false
    second.consentWithdrawalPending = true
    let third = UserDefaultsFinanceKitSyncPreferences(defaults: defaults) { "original" }
    #expect(third.consentAcknowledged == false)
    #expect(third.consentWithdrawalPending)
  }
}
