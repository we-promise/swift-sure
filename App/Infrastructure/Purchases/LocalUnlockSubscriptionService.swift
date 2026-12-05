#if SURE_LOCAL_UNLOCK
import Foundation

/// Stands in for the App Store in the build Jason signs for his own phone.
/// That build carries another App ID, so the real plans never load and setup
/// would stop at the paywall. This shows sample plans and "buys" on the
/// device only: nothing is charged and no entitlement exists anywhere else.
/// Compiled only where `SURE_LOCAL_UNLOCK` is set, which no shipped build does.
@MainActor
final class LocalUnlockSubscriptionService: SubscriptionServicing {
  private static let key = "sureLocalUnlockExpiration"
  private let defaults = UserDefaults.standard
  private var changed: (@MainActor () async -> Void)?

  func plans() async throws -> [SubscriptionPlan] {
    [
      SubscriptionPlan(id: "local.annual", price: "$9.99", isAnnual: true, trialDuration: "7 days",
        title: "Yearly (test)", billingPeriod: "1 year", monthlyEquivalent: "$0.83", savingsPercent: 16,
        familyShareable: true),
      SubscriptionPlan(id: "local.monthly", price: "$0.99", isAnnual: false, trialDuration: "7 days",
        title: "Monthly (test)", billingPeriod: "1 month", familyShareable: true)
    ]
  }

  func entitlement() async -> SubscriptionEntitlement? {
    guard let end = defaults.object(forKey: Self.key) as? Date, end > .now else { return nil }
    return SubscriptionEntitlement(expiration: end, renewalCancelled: false)
  }

  func purchase(_ id: String) async throws -> SubscriptionPurchaseOutcome {
    defaults.set(Date.now.addingTimeInterval(30 * 86_400), forKey: Self.key)
    return .completed
  }

  func restore() async throws {}

  func observe(_ changed: @escaping @MainActor () async -> Void) async { self.changed = changed }
}
#endif
