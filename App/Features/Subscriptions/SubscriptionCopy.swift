import Foundation

/// Words on the subscription screen that depend on the plan.
enum SubscriptionCopy {
  /// What the plan costs and when, under the purchase button.
  static func terms(for plan: SubscriptionPlan) -> String {
    let price = plan.isAnnual
      ? String(localized: "\(plan.price) a year")
      : String(localized: "\(plan.price) a month")
    if plan.hasTrial {
      return String(localized: "Then \(price). Cancel anytime.")
    }
    return String(localized: "\(price). Cancel anytime.")
  }
}
