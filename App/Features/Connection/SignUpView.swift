import SwiftUI

/// A new account on the server: the fields `POST /api/v1/auth/signup` takes,
/// and what is wrong with them in plain words before anything is sent.
struct SignUpView: View {
  @Bindable var connection: SureConnection
  var leading: SetupLeading
  @FocusState private var focus: Field?
  /// Problems are shown once the person has tried, not while they type.
  @State private var hasTried = false
  /// A failure from before this screen is not this sign-up's problem.
  @State private var hasSent = false

  private enum Field { case firstName, lastName, email, password, inviteCode }
  private var isConnecting: Bool { connection.status == .connecting }

  var body: some View {
    SetupStepScaffold(
      title: "Create an account.",
      detail: "On \(connection.serverDisplayName)",
      leading: leading,
      content: {
        VStack(spacing: 12) {
          TextField("First name", text: $connection.firstName, prompt: prompt("First name"))
            .textContentType(.givenName)
            .focused($focus, equals: .firstName)
            .submitLabel(.next)
            .onSubmit { focus = .lastName }
            .setupField(isFocused: focus == .firstName)
          TextField("Last name", text: $connection.lastName, prompt: prompt("Last name"))
            .textContentType(.familyName)
            .focused($focus, equals: .lastName)
            .submitLabel(.next)
            .onSubmit { focus = .email }
            .setupField(isFocused: focus == .lastName)
          TextField("Email", text: $connection.email, prompt: prompt("Email"))
            .textContentType(.username)
            .focused($focus, equals: .email)
            .submitLabel(.next)
            .onSubmit { focus = .password }
            #if os(iOS)
            .keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            #endif
            .setupField(isFocused: focus == .email)
          SecureField("Password", text: $connection.password, prompt: prompt("Password"))
            .textContentType(.newPassword)
            .focused($focus, equals: .password)
            .submitLabel(.next)
            .onSubmit { focus = .inviteCode }
            .setupField(isFocused: focus == .password)
          Text("At least 8 characters, with upper and lower case, a number and a symbol.")
            .font(SureTheme.small)
            .foregroundStyle(SetupPalette.ink.opacity(0.6))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
          TextField("Invite code", text: $connection.inviteCode, prompt: prompt("Invite code, if you have one"))
            .focused($focus, equals: .inviteCode)
            .submitLabel(.go)
            .onSubmit(submit)
            #if os(iOS)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            #endif
            .setupField(isFocused: focus == .inviteCode)
          if let problem { SetupProblem(message: problem) }
        }
      },
      actions: {
        SetupPrimaryButton(title: "Create account", isBusy: isConnecting, action: submit)
          .disabled(isConnecting || !connection.canSignInWithPasskey)
        if isConnecting {
          SetupQuietButton(title: "Cancel", action: connection.cancelAuthentication)
        }
      }
    )
  }

  /// What the person got wrong, or what the server said, once they have tried.
  private var problem: String? {
    guard hasTried else { return nil }
    if let local = connection.signUpProblem { return local.message }
    if hasSent, case .failed(let message) = connection.status { return message }
    return nil
  }

  private func prompt(_ text: LocalizedStringKey) -> Text {
    Text(text).foregroundStyle(SetupPalette.ink.opacity(0.4))
  }

  private func submit() {
    guard !isConnecting else { return }
    hasTried = true
    guard connection.canSignUp else { return }
    hasSent = true
    Task { await connection.signUp() }
  }
}

extension SignUpProblem {
  var message: String {
    switch self {
    case .emailMissing: String(localized: "Enter your email address.")
    case .emailInvalid: String(localized: "That email address doesn’t look right.")
    case .passwordTooShort: String(localized: "The password needs at least 8 characters.")
    case .passwordNeedsMixedCase: String(localized: "The password needs an upper-case and a lower-case letter.")
    case .passwordNeedsNumber: String(localized: "The password needs a number.")
    case .passwordNeedsSymbol: String(localized: "The password needs a symbol, such as ! or #.")
    }
  }
}
