import SwiftUI

/// What follows a single sign-on that Sure did not recognise: make a new
/// account for it when the server allows that, or sign in to the account it
/// belongs to and link the two.
struct SSOOnboardingHandoffView: View {
  var context: MobileSSOOnboardingContext
  @Bindable var connection: SureConnection
  var goBack: () -> Void
  @State private var mode: Mode
  @State private var hasTried = false
  @FocusState private var focus: Field?

  private enum Mode { case create, link }
  private enum Field { case firstName, lastName, email, password }

  init(context: MobileSSOOnboardingContext, connection: SureConnection, goBack: @escaping () -> Void) {
    self.context = context
    _connection = Bindable(connection)
    self.goBack = goBack
    _mode = State(initialValue: context.allowsAccountCreation ? .create : .link)
  }

  private var isConnecting: Bool { connection.status == .connecting }

  var body: some View {
    SetupStepScaffold(
      title: mode == .create ? "Create your account." : "Link your account.",
      detail: detail,
      leading: .back(goBack),
      content: {
        VStack(spacing: 12) {
          if mode == .create { nameFields } else { accountFields }
          if hasTried, case .failed(let message) = connection.status { SetupProblem(message: message) }
        }
      },
      actions: {
        SetupPrimaryButton(
          title: mode == .create ? "Create account" : "Link and sign in",
          isBusy: isConnecting,
          action: submit
        )
        .disabled(!canSubmit || isConnecting)
        if context.allowsAccountCreation {
          SetupQuietButton(
            title: mode == .create ? "I already have a Sure account" : "Create a new account instead",
            action: switchMode
          )
          .disabled(isConnecting)
        }
      }
    )
    .onAppear(perform: connection.adoptSSOOnboardingDetails)
    .onChange(of: connection.status) { _, status in
      if status == .connecting { hasTried = true }
    }
  }

  private var detail: LocalizedStringKey {
    switch (mode, context.email) {
    case (.create, let email?): "A new Sure account for \(email)."
    case (.create, nil): "A new Sure account for this sign-in."
    case (.link, _): "Sign in to your Sure account once. After that, this sign-in opens it."
    }
  }

  private var nameFields: some View {
    Group {
      TextField("First name", text: $connection.firstName, prompt: prompt("First name"))
        .textContentType(.givenName)
        .focused($focus, equals: .firstName)
        .submitLabel(.next)
        .onSubmit { focus = .lastName }
        .setupField(isFocused: focus == .firstName)
      TextField("Last name", text: $connection.lastName, prompt: prompt("Last name"))
        .textContentType(.familyName)
        .focused($focus, equals: .lastName)
        .submitLabel(.go)
        .onSubmit(submit)
        .setupField(isFocused: focus == .lastName)
    }
  }

  private var accountFields: some View {
    Group {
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
        .textContentType(.password)
        .focused($focus, equals: .password)
        .submitLabel(.go)
        .onSubmit(submit)
        .setupField(isFocused: focus == .password)
    }
  }

  private func prompt(_ text: LocalizedStringKey) -> Text {
    Text(text).foregroundStyle(SetupPalette.ink.opacity(0.4))
  }

  private var canSubmit: Bool {
    mode == .create ? connection.canCreateSSOAccount : connection.canLinkSSOAccount
  }

  private func switchMode() {
    hasTried = false
    mode = mode == .create ? .link : .create
  }

  private func submit() {
    guard canSubmit, !isConnecting else { return }
    Task {
      if mode == .create { await connection.createSSOAccount() } else { await connection.linkSSOAccount() }
    }
  }
}
