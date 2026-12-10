import Foundation
import Observation
import SureKit

/// Connection-screen drafts and intents; committed identity belongs to the session.
@MainActor
@Observable
final class SureConnection {
  var serverURL: String {
    didSet { if oldValue != serverURL { resetSecondFactor() } }
  }
  var apiKey: String
  var email = "" {
    didSet { if oldValue != email { resetSecondFactor() } }
  }
  var password = "" {
    didSet { if oldValue != password { resetSecondFactor() } }
  }
  var secondFactorCode = "" {
    didSet { if !secondFactorCode.isEmpty { secondFactorRejected = false } }
  }
  /// Drafts for a new account. The names are also what a new account from
  /// single sign-on is given.
  var firstName = ""
  var lastName = ""
  var inviteCode = ""
  private(set) var requiresSecondFactor = false
  private(set) var secondFactorRejected = false
  /// Counts Log Outs that have finished, including their app data reset, even
  /// when part of the cleanup failed. First run is rebuilt from this, not from
  /// `isSignedOut`, which turns true before the reset has run.
  private(set) var completedLogOuts = 0
  let authentication: any ConnectionAuthenticating

  init(initialState: SureConnectionInitialState, authentication: any ConnectionAuthenticating) {
    self.authentication = authentication
    serverURL = initialState.serverURL
    apiKey = initialState.isExplicitlySignedOut ? "" : initialState.credentials.apiKey ?? ""
  }

  var status: ConnectionStatus { authentication.status }
  var isConfigured: Bool { authentication.isConfigured }
  var isSignedOut: Bool { authentication.isSignedOut }
  var sessionGeneration: Int { authentication.generation }
  var pendingSSOOnboarding: MobileSSOOnboardingContext? { authentication.pendingOnboarding }
  var canLogOut: Bool { authentication.canLogOut }
  var allowsWalletPreview: Bool { authentication.allowsWalletPreview }
  var connectedSnapshotIdentity: String? { authentication.connectionID }
  var connectedServerURL: URL? { authentication.serverURL }
  var serverWebsiteURL: URL? {
    try? OAuthServerURL(serverURL.trimmingCharacters(in: .whitespacesAndNewlines)).url
  }
  var serverDisplayName: String {
    guard let host = serverWebsiteURL?.host, !host.isEmpty else { return "Sure" }
    return host
  }
  var isDemoServer: Bool {
    SureDemoServer.matchesBaseURL(try? OAuthServerURL(serverURL.trimmingCharacters(in: .whitespacesAndNewlines)).url)
  }
  var isOAuthConnected: Bool { authentication.isOAuthConnected }
  var isAPIKeyStored: Bool {
    !normalizedAPIKey.isEmpty && authentication.matchesStoredAPIKey(normalizedAPIKey)
  }
  var canConnectWithAPIKey: Bool { !normalizedAPIKey.isEmpty && canSignInWithPasskey }
  var canSignInWithPasskey: Bool {
    (try? OAuthServerURL(serverURL.trimmingCharacters(in: .whitespacesAndNewlines))) != nil
  }
  var canSignInWithPassword: Bool {
    !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.isEmpty && canSignInWithPasskey
      && (!requiresSecondFactor || !secondFactorCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
  }

  func signInWithPasskey() async { await signIn(.passkey) }
  func prepareDemoSignIn() {
    resetSecondFactor()
    authentication.cancelOnboarding()
    serverURL = SureDemoServer.baseURL.absoluteString
    apiKey = ""
    email = SureDemoServer.email
    password = SureDemoServer.password
  }

  /// Clears a demo draft so sign-in asks for the person's own server.
  func prepareServerSignIn() {
    guard isDemoServer else { return }
    resetSecondFactor()
    authentication.cancelOnboarding()
    serverURL = ""
    apiKey = ""
    email = ""
    password = ""
  }

  func signInWithPassword() async {
    let submittedServer = serverURL
    let submittedEmail = email
    let submittedPassword = password
    let code = requiresSecondFactor ? secondFactorCode.trimmingCharacters(in: .whitespacesAndNewlines) : nil
    await signIn(.password(email: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password, otpCode: code))
    if status == .requiresSecondFactor,
       serverURL == submittedServer, email == submittedEmail, password == submittedPassword {
      requiresSecondFactor = true
      secondFactorRejected = code != nil
      secondFactorCode = ""
    }
  }
  func signIn(with provider: SSOProvider) async { await signIn(.provider(provider)) }

  // MARK: New accounts

  private var signUpDetails: SignUpDetails {
    SignUpDetails(email: email, password: password, firstName: firstName, lastName: lastName, inviteCode: inviteCode)
  }
  /// What stops these details being sent, if anything.
  var signUpProblem: SignUpProblem? { signUpDetails.problem }
  var canSignUp: Bool { signUpProblem == nil && canSignInWithPasskey }

  /// Makes a new account on the server and signs in to it.
  func signUp() async {
    guard canSignUp else { return }
    await signIn(.signUp(signUpDetails))
  }

  /// Fills the drafts with what the sign-in provider said about the person.
  func adoptSSOOnboardingDetails() {
    guard let onboarding = pendingSSOOnboarding else { return }
    if email.isEmpty { email = onboarding.email ?? "" }
    if firstName.isEmpty { firstName = onboarding.firstName ?? "" }
    if lastName.isEmpty { lastName = onboarding.lastName ?? "" }
  }

  var canLinkSSOAccount: Bool {
    pendingSSOOnboarding != nil && !password.isEmpty
      && !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && canSignInWithPasskey
  }

  /// Signs in to an existing account and ties the pending single sign-on to it.
  func linkSSOAccount() async {
    guard canLinkSSOAccount, let onboarding = pendingSSOOnboarding else { return }
    await signIn(.linkSSO(linkingCode: onboarding.linkingCode,
      email: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password))
    // A password that was not accepted is not kept for another go.
    password = ""
  }

  var canCreateSSOAccount: Bool {
    pendingSSOOnboarding?.allowsAccountCreation == true && canSignInWithPasskey
  }

  /// Makes a new account for the pending single sign-on.
  func createSSOAccount() async {
    guard canCreateSSOAccount, let onboarding = pendingSSOOnboarding else { return }
    let details = SignUpDetails(email: "", password: "", firstName: firstName, lastName: lastName)
    await signIn(.createSSOAccount(linkingCode: onboarding.linkingCode,
      firstName: details.firstName, lastName: details.lastName))
  }

  private func clearAccountDrafts() {
    firstName = ""
    lastName = ""
    inviteCode = ""
  }

  func connectWithAPIKey() async { await signIn(.apiKey(normalizedAPIKey)) }
  func cancelAuthentication() {
    authentication.cancel()
    secondFactorCode = ""
    secondFactorRejected = false
  }
  func cancelSecondFactor() {
    authentication.cancel()
    resetSecondFactor()
    password = ""
  }

  private func resetSecondFactor() {
    requiresSecondFactor = false
    secondFactorRejected = false
    secondFactorCode = ""
  }

  func cancelSSOOnboarding() {
    authentication.cancel()
    authentication.cancelOnboarding()
    password = ""
  }

  func suspendAuthentication() {
    resetSecondFactor()
    authentication.cancel()
    apiKey = ""
    email = ""
    password = ""
    clearAccountDrafts()
    authentication.cancelOnboarding()
  }

  func logOut() async {
    resetSecondFactor()
    apiKey = ""
    email = ""
    password = ""
    clearAccountDrafts()
    await authentication.logOut()
    serverURL = ""
    completedLogOuts += 1
  }

  private func signIn(_ method: AuthenticationMethod) async {
    switch method {
    case .password: break
    default: resetSecondFactor()
    }
    await authentication.signIn(method, serverURL: serverURL)
    if status == .connected {
      serverURL = connectedServerURL?.absoluteString ?? serverURL
      if case .apiKey(let key) = method { apiKey = key } else { apiKey = "" }
      password = ""
      clearAccountDrafts()
    }
  }

  private var normalizedAPIKey: String { apiKey.trimmingCharacters(in: .whitespacesAndNewlines) }
}

extension SureConnection: ConnectionStateProviding { }
