/// What stops a new account being sent to Sure, before anything is sent.
enum SignUpProblem: Equatable, Sendable {
  case emailMissing, emailInvalid
  case passwordTooShort, passwordNeedsMixedCase, passwordNeedsNumber, passwordNeedsSymbol
}
