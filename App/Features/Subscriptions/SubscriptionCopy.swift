import Foundation

/// Words on the subscription screen that depend on the plan.
enum SubscriptionCopy {
  /// What the plan costs and when, under the purchase button.
  static func terms(for plan: SubscriptionPlan) -> String {
    let price = plan.isAnnual
      ? String(localized: "\(plan.price) a year")
      : String(localized: "\(plan.price) a month")
    if let trial = plan.trialDuration {
      return String(localized: "\(trial) free, then \(price). Cancel any time.")
    }
    return String(localized: "\(price). Cancel any time.")
  }

  /// The second line of a plan when there is more than one to choose from.
  static func detail(for plan: SubscriptionPlan) -> String {
    if let equivalent = plan.monthlyEquivalent {
      return String(localized: "\(equivalent) a month, billed yearly")
    }
    return plan.isAnnual ? String(localized: "Billed yearly") : String(localized: "Billed monthly")
  }
}
