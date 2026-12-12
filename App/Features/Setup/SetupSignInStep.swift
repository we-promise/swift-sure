import SureKit
import SwiftUI

/// Signing in to the server: email and password first, then Apple, Google or
/// a passkey.
struct SetupSignInStep: View {
  @Bindable var connection: SureConnection
  /// The single sign-on providers this server offers, as it names them.
  var providers: [SSOProvider] = []
  var leading: SetupLeading
  var showOtherWays: () -> Void
  /// Opens the step for making a new account; nil where there is none.
  var showSignUp: (() -> Void)? = nil
  @FocusState private var focus: Field?
  /// A failure left over from before this screen, such as a sign-out, is not
  /// this sign-in's problem and is not shown.
  @State private var hasTried = false

  private enum Field { case email, password }
  private var isConnecting: Bool { connection.status == .connecting }
  private var providersEnabled: Bool { connection.canSignInWithPasskey && !isConnecting }

  var body: some View {
    SetupStepScaffold(
      title: "Sign in.",
      detail: "To \(connection.serverDisplayName)",
      leading: leading,
      content: {
        VStack(spacing: 12) {
          TextField("Email", text: $connection.email, prompt: Text("Email").foregroundStyle(SetupPalette.ink.opacity(0.4)))
            .textContentType(.username)
            .focused($focus, equals: .email)
            .submitLabel(.next)
            .onSubmit { focus = .password }
            .keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .setupField(isFocused: focus == .email)
          SecureField("Password", text: $connection.password, prompt: Text("Password").foregroundStyle(SetupPalette.ink.opacity(0.4)))
            .textContentType(.password)
            .focused($focus, equals: .password)
            .submitLabel(.go)
            .onSubmit(signIn)
            .setupField(isFocused: focus == .password)
          if hasTried, case .failed(let message) = connection.status { SetupProblem(message: message) }
          SetupPrimaryButton(title: "Continue", isBusy: isConnecting, action: signIn)
            .disabled(!connection.canSignInWithPassword || isConnecting)
            .padding(.top, 4)
          if isConnecting {
            SetupQuietButton(title: "Cancel", action: connection.cancelAuthentication)
          }
          otherWays.padding(.top, 16)
        }
      },
      actions: { SetupQuietButton(title: "Use an API key", action: showOtherWays) }
    )
    .onChange(of: connection.status) { _, status in
      if status == .connecting { hasTried = true }
    }
  }

  private var otherWays: some View {
    VStack(spacing: 10) {
      HStack(spacing: 12) {
        Rectangle().fill(SetupPalette.ink.opacity(0.12)).frame(height: 1)
        Text("or").font(SureTheme.small).foregroundStyle(SetupPalette.ink.opacity(0.5))
        Rectangle().fill(SetupPalette.ink.opacity(0.12)).frame(height: 1)
      }
      .padding(.bottom, 6)
      .accessibilityHidden(true)
      ForEach(providers, id: \.self) { provider in
        Button { Task { await connection.signIn(with: provider) } } label: {
          HStack(spacing: 8) {
            if provider.isGoogle {
              Image("GoogleLogo").resizable().scaledToFit().frame(width: 18, height: 18)
            } else {
              Image(systemName: provider.isApple ? "apple.logo" : "person.badge.shield.checkmark.fill")
            }
            Text(verbatim: provider.label)
          }
        }
        .accessibilityHint("Opens your server’s secure sign-in page")
      }
      Button { Task { await connection.signInWithPasskey() } } label: {
        Label("Continue with Passkey", systemImage: "person.badge.key.fill")
      }
      .accessibilityHint("Opens Sure’s secure passkey sign-in page")
      if let showSignUp {
        Button("Create an account", action: showSignUp)
          .accessibilityHint("Makes a new account on this Sure server")
      }
    }
    .buttonStyle(SetupGlassButtonStyle())
    .disabled(!providersEnabled)
  }

  private func signIn() {
    guard connection.canSignInWithPassword, !isConnecting else { return }
    Task { await connection.signInWithPassword() }
  }
}

/// Public sample credentials are fixed to the demo. This screen does not
/// write to the connection until the person chooses to continue.
struct SetupDemoSignInStep: View {
  var leading: SetupLeading
  var proceed: () -> Void

  var body: some View {
    SetupStepScaffold(
      title: "Try the Sure demo.",
      detail: "Explore with sample data. No personal information needed.",
      leading: leading,
      content: {
        VStack(alignment: .leading, spacing: 12) {
          field("Server", value: SureDemoServer.baseURL.absoluteString)
            .accessibilityIdentifier("demo-server")
          field("Email", value: SureDemoServer.email)
            .accessibilityIdentifier("demo-email")
          VStack(alignment: .leading, spacing: 4) {
            Text("Password").font(SureTheme.small)
            SecureField("Password", text: .constant(SureDemoServer.password))
              .setupField(isFocused: false)
              .disabled(true)
              .accessibilityLabel("Demo password")
              .accessibilityValue("Already filled in")
              .accessibilityIdentifier("demo-password")
          }
        }
      },
      actions: { SetupPrimaryButton(title: "Continue", action: proceed) }
    )
  }

  private func field(_ label: LocalizedStringKey, value: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(label).font(SureTheme.small)
      Text(verbatim: value)
        .frame(maxWidth: .infinity, alignment: .leading)
        .setupField(isFocused: false)
    }
    .accessibilityElement(children: .combine)
  }
}

/// The code from an authenticator app, on a screen of its own.
struct SetupSecondFactorStep: View {
  @Bindable var connection: SureConnection
  @FocusState private var isFocused: Bool

  private var isConnecting: Bool { connection.status == .connecting }

  var body: some View {
    SetupStepScaffold(
      title: "Enter your code.",
      detail: "From your authenticator app.",
      leading: .back(connection.cancelSecondFactor),
      content: {
        VStack(spacing: 12) {
          TextField("Authentication code", text: $connection.secondFactorCode,
            prompt: Text(verbatim: "000000").foregroundStyle(SetupPalette.ink.opacity(0.3)))
            .textContentType(.oneTimeCode)
            .focused($isFocused)
            .onSubmit(submit)
            .keyboardType(.numberPad)
            .font(SureTheme.font(24, .medium, relativeTo: .title2).monospacedDigit())
            .setupField(isFocused: isFocused)
            .privacySensitive()
          if connection.secondFactorRejected {
            SetupProblem(message: String(localized: "That code wasn’t accepted. Enter a new code."))
          } else if case .failed(let message) = connection.status {
            SetupProblem(message: message)
          }
        }
      },
      actions: {
        SetupPrimaryButton(title: "Continue", isBusy: isConnecting, action: submit)
          .disabled(!connection.canSignInWithPassword || isConnecting)
      }
    )
    .task { isFocused = true }
  }

  private func submit() {
    guard connection.canSignInWithPassword, !isConnecting else { return }
    Task { await connection.signInWithPassword() }
  }
}
