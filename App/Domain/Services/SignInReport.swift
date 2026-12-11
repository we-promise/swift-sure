/// How a sign-in to a Sure server ended, in fixed categories only: never the
/// address, an email, a credential or the server's own words.
struct SignInReport: Equatable, Sendable {
  var method: SignInMethod
  /// Nil when the sign-in went through.
  var failure: SignInFailure?
  var httpStatus: Int?
  var isDemo: Bool
}

enum SignInMethod: String, Equatable, Sendable, CaseIterable {
  case password, passkey, provider
  case apiKey = "api_key"
  case signUp = "sign_up"
  case linkAccount = "link_account"
  case createAccount = "create_account"
}

/// Why a sign-in did not go through. A closed vocabulary that is safe to send
/// to diagnostics and analytics.
enum SignInFailure: String, Equatable, Sendable, CaseIterable {
  case invalidAddress = "invalid_address"
  case subscription
  case transport
  case timedOut = "timed_out"
  case credentialsRejected = "credentials_rejected"
  /// The credentials were accepted but lack the access sign-in needs, such as
  /// an API key without the read scope.
  case permission
  case secondFactorRejected = "second_factor_rejected"
  case accountRejected = "account_rejected"
  case linkFailed = "link_failed"
  case providerFailed = "provider_failed"
  case registration
  case couldNotStart = "could_not_start"
  case invalidResponse = "invalid_response"
  case server
  case storage
  /// A sign-in gateway (a forward-auth proxy) answered in Sure's place.
  case signInGateway = "sign_in_gateway"
  case movedAddress = "moved_address"
  case unknown
}
