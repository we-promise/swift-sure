import Foundation

/// What `POST /api/v1/auth/signup` takes for a new account. The names and the
/// invite code are optional in Sure's contract; the email and password are not.
struct SignUpDetails: Equatable, Sendable {
  var email: String
  var password: String
  var firstName: String?
  var lastName: String?
  var inviteCode: String?

  init(email: String, password: String, firstName: String? = nil, lastName: String? = nil, inviteCode: String? = nil) {
    self.email = email.trimmingCharacters(in: .whitespacesAndNewlines)
    self.password = password
    self.firstName = Self.optional(firstName)
    self.lastName = Self.optional(lastName)
    self.inviteCode = Self.optional(inviteCode)
  }

  /// The first thing wrong with these details, checked before anything is
  /// sent. The password rule is the one Sure documents for sign-up: at least
  /// eight characters, with upper and lower case, a number and a symbol.
  var problem: SignUpProblem? {
    guard !email.isEmpty else { return .emailMissing }
    let parts = email.split(separator: "@", omittingEmptySubsequences: false)
    guard parts.count == 2, !parts[0].isEmpty, parts[1].contains("."), !email.contains(" ") else {
      return .emailInvalid
    }
    guard password.count >= 8 else { return .passwordTooShort }
    guard password.contains(where: \.isUppercase), password.contains(where: \.isLowercase) else {
      return .passwordNeedsMixedCase
    }
    guard password.contains(where: \.isNumber) else { return .passwordNeedsNumber }
    guard password.contains(where: { !$0.isLetter && !$0.isNumber && !$0.isWhitespace }) else {
      return .passwordNeedsSymbol
    }
    return nil
  }

  private static func optional(_ value: String?) -> String? {
    guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
    return trimmed
  }
}
