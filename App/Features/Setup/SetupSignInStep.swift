import SwiftUI

/// Password sign-in stays on the page. The server’s providers and other routes share one sheet.
struct SetupSignInStep: View {
  @Bindable var connection: SureConnection
  /// The single sign-on providers this server offers, as it names them.
  var providers: [SSOProvider] = []
  var leading: SetupLeading
  @State private var panel: Panel?
  private enum Panel: String, Identifiable {
    case methods, key
    var id: String { rawValue }
  }
  /// Opens the step for making a new account; nil where there is none.
  var showSignUp: (() -> Void)? = nil
  @FocusState private var focus: Field?
  @Environment(\.scenePhase) private var scenePhase
  @State private var showsPassword = false
  /// A failure left over from before this screen, such as a sign-out, is not
  /// this sign-in's problem and is not shown.
  @State private var hasTried = false

  private enum Field { case email, password }
  private var isConnecting: Bool { connection.status == .connecting }

  var body: some View {
    SetupStepScaffold(
      title: "Sign in",
      detail: "\(connection.signInAddress)",
      detailAccessibilityLabel: "Server address: \(connection.signInAddress)",
      leading: leading,
      centersForm: focus == nil,
      content: {
        VStack(spacing: 12) {
          VStack(spacing: 0) {
            TextField("Email", text: $connection.email, prompt: Text("Email").foregroundStyle(SetupPalette.placeholder))
              .textContentType(.username)
              .focused($focus, equals: .email)
              .submitLabel(.next)
              .onSubmit { focus = .password }
              .keyboardType(.emailAddress)
              .textInputAutocapitalization(.never)
              .autocorrectionDisabled()
              .frame(minHeight: 56)
            Rectangle().fill(SetupPalette.ink.opacity(0.28)).frame(height: 1)
            passwordField
          }
          .textFieldStyle(.plain)
          .font(SureTheme.body)
          .padding(.horizontal, 16)
          .background(SetupPalette.panel.opacity(0.9), in: .rect(cornerRadius: 16))
          .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(SetupPalette.ink.opacity(0.16)) }
          if hasTried, case .failed(let message) = connection.status { SetupProblem(message: message) }
        }
      },
      actions: {
        SetupPrimaryButton(title: "Sign in", isBusy: isConnecting, action: signIn)
          .disabled(!connection.canSignInWithPassword || isConnecting)
        if isConnecting {
          SetupQuietButton(title: "Cancel", action: connection.cancelAuthentication)
        } else {
          SetupQuietButton(title: "More options") {
            focus = nil
            showsPassword = false
            panel = .methods
          }
          .accessibilityHint("Shows other sign-in methods and account options")
        }
      }
    )
    .sheet(item: $panel) { selection in
      VStack(spacing: 14) {
        switch selection {
        case .methods:
          Text("Sign-in options").font(SureTheme.bodyStrong).accessibilityAddTraits(.isHeader)
          ScrollView {
            VStack(spacing: 10) {
              ForEach(providers, id: \.self) { provider in providerButton(provider) }
              Button("Use a passkey") {
                panel = nil
                Task { await connection.signInWithPasskey() }
              }
              Button("Use an API key") { panel = .key }
              if let showSignUp {
                Button("Create an account") {
                  panel = nil
                  showSignUp()
                }
              }
            }
            .buttonStyle(SetupGlassButtonStyle())
            .disabled(!connection.canSignInWithPasskey || isConnecting)
          }
          .scrollBounceBehavior(.basedOnSize)
        case .key:
          Text("Use an API key").font(SureTheme.bodyStrong)
          Text(verbatim: connection.signInAddress)
            .font(SureTheme.small)
            .accessibilityLabel("Server address: \(connection.signInAddress)")
          SecureField("API key", text: $connection.apiKey).setupField(isFocused: false)
          SetupPrimaryButton(title: "Connect") {
            panel = nil
            Task { await connection.connectWithAPIKey() }
          }.disabled(!connection.canConnectWithAPIKey || isConnecting)
        }
        SetupQuietButton(title: "Cancel") { panel = nil }
      }
      .padding(24)
      .presentationBackground(SetupPalette.ground)
      .presentationDetents([.height(selection == .methods ? optionsHeight : 340), .large])
      .presentationDragIndicator(.visible)
    }
    .onChange(of: scenePhase) { _, phase in
      if phase != .active { showsPassword = false }
    }
    .onChange(of: connection.status) { _, status in
      if status == .connecting || status == .connected {
        showsPassword = false
        hasTried = true
        panel = nil
      }
    }
  }

  private var optionsHeight: CGFloat {
    // Allow room for the heading, Cancel, and up to five rows before scrolling.
    let rows = providers.count + 2 + (showSignUp == nil ? 0 : 1)
    return 144 + 62 * CGFloat(min(rows, 5))
  }

  private var passwordField: some View {
    let prompt = Text("Password").foregroundStyle(SetupPalette.placeholder)
    return HStack(spacing: 8) {
      Group {
        if showsPassword {
          TextField("Password", text: $connection.password, prompt: prompt)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .privacySensitive()
        } else {
          SecureField("Password", text: $connection.password, prompt: prompt)
        }
      }
      .textContentType(.password)
      .focused($focus, equals: .password)
      .submitLabel(.go)
      .onSubmit(signIn)
      Button {
        showsPassword.toggle()
      } label: {
        Image(systemName: showsPassword ? "eye.slash" : "eye")
          .font(.system(size: 17, weight: .medium))
          .foregroundStyle(SetupPalette.ink.opacity(0.82))
          .frame(width: 44, height: 44)
          .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(showsPassword ? Text("Hide password") : Text("Show password"))
    }
    .frame(minHeight: 56)
  }

  private func providerButton(_ provider: SSOProvider) -> some View {
    Button {
      panel = nil
      Task { await connection.signIn(with: provider) }
    } label: {
      HStack(spacing: 8) {
        if provider.isGoogle {
          Image("GoogleLogo").resizable().scaledToFit().frame(width: 18, height: 18)
        } else {
          Image(systemName: provider.isApple ? "apple.logo" : "checkmark.shield")
        }
        Text(verbatim: provider.label)
      }
    }
    .accessibilityHint("Opens your server’s secure sign-in page")
  }

  private func signIn() {
    guard connection.canSignInWithPassword, !isConnecting else { return }
    Task { await connection.signInWithPassword() }
  }
}

/// The code from an authenticator app, on a screen of its own.
struct SetupSecondFactorStep: View {
  @Bindable var connection: SureConnection
  @FocusState private var isFocused: Bool

  private var isConnecting: Bool { connection.status == .connecting }

  var body: some View {
    SetupStepScaffold(
      title: "Verification code",
      leading: .back(connection.cancelSecondFactor),
      centersForm: true,
      content: {
        VStack(spacing: 12) {
          TextField("Authentication code", text: $connection.secondFactorCode,
            prompt: Text(verbatim: "000000").foregroundStyle(SetupPalette.codePlaceholder))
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
        SetupPrimaryButton(title: "Verify code", isBusy: isConnecting, action: submit)
          .disabled(!connection.canSignInWithPassword || isConnecting)
      }
    )
    .task { isFocused = connection.secondFactorCode.isEmpty }
  }

  private func submit() {
    guard connection.canSignInWithPassword, !isConnecting else { return }
    Task { await connection.signInWithPassword() }
  }
}
