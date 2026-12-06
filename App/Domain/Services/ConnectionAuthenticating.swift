import Foundation

@MainActor
protocol ConnectionAuthenticating: AnyObject {
  var status: ConnectionStatus { get }
  var pendingOnboarding: MobileSSOOnboardingContext? { get }
  var isConfigured: Bool { get }
  var isSignedOut: Bool { get }
  var generation: Int { get }
  var canLogOut: Bool { get }
  var allowsWalletPreview: Bool { get }
  var connectionID: String? { get }
  var serverURL: URL? { get }
  var isOAuthConnected: Bool { get }
  func matchesStoredAPIKey(_ key: String) -> Bool
  func signIn(_ method: AuthenticationMethod, serverURL: String) async
  func cancel()
  func cancelOnboarding()
  func logOut() async
}

enum AuthenticationMethod {
  case apiKey(String), passkey, password(email: String, password: String, otpCode: String? = nil), provider(SSOProvider)
  /// A new account, made with `POST /api/v1/auth/signup`.
  case signUp(SignUpDetails)
  /// Finishes a single sign-on that Sure did not recognise, by signing in to
  /// the account it belongs to or by making a new one.
  case linkSSO(linkingCode: String, email: String, password: String)
  case createSSOAccount(linkingCode: String, firstName: String?, lastName: String?)

  /// True for the two ways out of an unrecognised single sign-on, which keep
  /// that hand-off open when they fail so the person can try again.
  var continuesOnboarding: Bool {
    switch self {
    case .linkSSO, .createSSOAccount: true
    default: false
    }
  }
}
