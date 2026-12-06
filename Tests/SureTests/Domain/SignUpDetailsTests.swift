import Testing
@testable import Sure

@Suite("Sign-up details")
struct SignUpDetailsTests {
  @Test("The first thing wrong is named, in the order the form asks", arguments: [
    ("", "Password1!", SignUpProblem.emailMissing),
    ("person", "Password1!", .emailInvalid),
    ("person@example", "Password1!", .emailInvalid),
    ("per son@example.com", "Password1!", .emailInvalid),
    ("person@example.com", "Pass1!", .passwordTooShort),
    ("person@example.com", "password1!", .passwordNeedsMixedCase),
    ("person@example.com", "PASSWORD1!", .passwordNeedsMixedCase),
    ("person@example.com", "Password!!", .passwordNeedsNumber),
    ("person@example.com", "Password11", .passwordNeedsSymbol)
  ])
  func problems(_ email: String, _ password: String, _ problem: SignUpProblem) {
    #expect(SignUpDetails(email: email, password: password).problem == problem)
  }

  @Test("Details that meet Sure's documented rule have no problem")
  func valid() {
    #expect(SignUpDetails(email: " person@example.com ", password: "Password1!").problem == nil)
  }

  @Test("Blank optional fields are left out, and the password is never trimmed")
  func normalisation() {
    let details = SignUpDetails(email: " person@example.com ", password: " Password1! ",
      firstName: "  ", lastName: " Lee ", inviteCode: "")
    #expect(details.email == "person@example.com")
    #expect(details.password == " Password1! ")
    #expect(details.firstName == nil)
    #expect(details.lastName == "Lee")
    #expect(details.inviteCode == nil)
  }
}
