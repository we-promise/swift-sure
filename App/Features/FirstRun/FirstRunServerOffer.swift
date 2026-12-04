/// What connecting a Sure server costs this person right now, as the App
/// Store reports it. Prices are never hard-coded: they differ by storefront,
/// and the trial is offered only once per Apple Account.
enum FirstRunServerOffer: Equatable, Sendable {
  /// A subscription or trial is already active.
  case included
  /// The monthly plan's display price, and the free trial when still on offer.
  case subscription(monthlyPrice: String, trial: String?)
  /// Plans have not loaded, or the App Store is unreachable.
  case unknown

  static func resolve(hasAccess: Bool, plans: [SubscriptionPlan]) -> FirstRunServerOffer {
    if hasAccess { return .included }
    guard let monthly = plans.first(where: { !$0.isAnnual }) else { return .unknown }
    return .subscription(monthlyPrice: monthly.price, trial: monthly.trialDuration)
  }
}
