import Foundation
import SureKit

enum MobileSSOError: Equatable, LocalizedError {
  case invalidCallback
  case invalidProviderResponse
  case mfaRequired
  case providerUnavailable
  case couldNotStart
  case signInFailed
  case server(Int)
  case transport
  /// The request ran out of time before the server answered.
  case timedOut
  /// Sure did not accept the details for a new account, in its own words.
  case rejected([String])
  case inviteCodeRequired
  /// The email or password for the account to link was not accepted.
  case linkRejected
  case linkNeedsSecondFactor
  case linkExpired
  case linkUnavailable
  case accountCreationUnavailable
  /// Something in front of Sure answered instead of Sure.
  case intercepted(InterceptedAnswer)

  var intercepted: InterceptedAnswer? {
    if case .intercepted(let answer) = self { answer } else { nil }
  }

  var errorDescription: String? {
    switch self {
    case .invalidCallback: "Sure returned an invalid sign-in response."
    case .invalidProviderResponse: "The sign-in provider returned an invalid response to Sure."
    case .mfaRequired: "This account requires a two-factor authentication code."
    case .providerUnavailable: "This sign-in provider isn’t available on this Sure server."
    case .couldNotStart: "The secure sign-in window couldn’t open."
    case .signInFailed: "Sure’s server couldn’t complete provider sign-in. Check its SSO logs."
    case .server(let statusCode): "Sure returned sign-in error \(statusCode)."
    case .transport: "The app could not reach the Sure server."
    case .timedOut: "The Sure server took too long to answer. Try again."
    case .rejected(let messages):
      messages.isEmpty
        ? "Sure didn’t accept those details. Check them and try again."
        : messages.map { $0.hasSuffix(".") ? $0 : $0 + "." }.joined(separator: " ")
    case .inviteCodeRequired: "This Sure server needs a valid invite code to create an account."
    case .linkRejected: "That email or password wasn’t accepted. Check them and try again."
    case .linkNeedsSecondFactor:
      "This account uses two-factor authentication, which can’t be linked from the app. Sign in with your email and password instead."
    case .linkExpired: "This sign-in took too long and has expired. Go back and start again."
    case .linkUnavailable: "An administrator removed this sign-in from Sure. Ask them to restore it."
    case .accountCreationUnavailable: "This Sure server doesn’t allow new accounts from this sign-in."
    case .intercepted(let answer): answer.message
    }
  }
}
