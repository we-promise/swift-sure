import SureKit

/// Closed event vocabulary: no financial data, identifiers, URLs, or free-form text.
@MainActor
protocol UsageAnalytics: AnyObject {
  func capture(_ event: UsageEvent)
  func resetIdentity()
}

enum UsageEvent: Equatable {
  case appOpened
  case screenViewed(UsageScreen)
  case financeKitSync(FinanceKitSyncStage)
  /// Setup's server step asked an address for Sure. Nil when it answered.
  case serverCheck(failure: ServerCheckFailure?)
  /// A sign-in ended. Nil failure when it went through.
  case signIn(method: SignInMethod, failure: SignInFailure?, isDemo: Bool)
}

enum UsageScreen: String, CaseIterable {
  case overview, activity, budget, assistant, more
  case connectionSettings = "connection_settings"
  case signIn = "sign_in"
  case onboarding
}
