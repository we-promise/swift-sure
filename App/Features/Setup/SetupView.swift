import SwiftUI

/// Setup, full screen: one step at a time from the paywall to "Open Sure".
struct SetupView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  var store: SetupStore
  var subscriptionAccess: SubscriptionAccessStore
  var connection: SureConnection
  /// Leaves setup before it is finished.
  var close: () -> Void
  /// Leaves setup because it is finished, or carries on behind the app.
  var finish: () -> Void
  /// Sign-in ways setup has no screen for, such as an API key.
  var showOtherWays: () -> Void

  var body: some View {
    ZStack { step.transition(reduceMotion ? .opacity : .asymmetric(
      insertion: .move(edge: .trailing).combined(with: .opacity),
      removal: .move(edge: .leading).combined(with: .opacity)
    )) }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(SetupPalette.ground.ignoresSafeArea())
    .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.45, bounce: 0), value: store.step)
    // `initial`: setup reopened at launch is made before the subscription and
    // the session have loaded, and they may settle before this view is up.
    .onChange(of: subscriptionAccess.hasAccess, initial: true) { store.accessChanged() }
    .onChange(of: connection.requiresSecondFactor) { _, required in store.secondFactorRequired(required) }
    .onChange(of: connection.status, initial: true) { _, status in
      if status == .connected, store.path == .server { store.signedIn() }
    }
  }

  @ViewBuilder private var step: some View {
    switch store.step {
    case .subscribe:
      SubscriptionAccessView(access: subscriptionAccess, sky: .dusk)
        .overlay(alignment: .topLeading) {
          SetupNavigationButton(symbol: "xmark", label: "Close", action: close)
        }
        .task { await subscriptionAccess.refresh() }
    case .server:
      SetupServerStep(store: store, connection: connection, leading: leading)
    case .signIn:
      if let onboarding = connection.pendingSSOOnboarding {
        SSOOnboardingHandoffView(
          context: onboarding,
          connection: connection,
          goBack: connection.cancelSSOOnboarding
        )
      } else {
        SetupSignInStep(connection: connection, providers: store.providers, leading: leading, showOtherWays: showOtherWays,
          showSignUp: store.showSignUp)
      }
    case .demoSignIn:
      SetupDemoSignInStep(leading: leading, proceed: store.continueToDemo)
    case .secondFactor:
      SetupSecondFactorStep(connection: connection)
    case .signUp:
      SignUpView(connection: connection, leading: leading)
    case .wallet:
      SetupWalletStep(store: store)
    case .walletCheck:
      SetupWalletCheckStep(store: store)
    case .notifications:
      SetupNotificationsStep(store: store)
    case .importing:
      SetupImportView(
        items: store.items,
        problem: importProblem,
        retry: store.retryImport,
        signInAgain: signInAgain,
        goBack: close,
        proceed: finish
      )
    }
  }

  private var importProblem: String? {
    guard store.importFailed else { return nil }
    return store.importProblem ?? String(localized: "Sure couldn’t be reached.")
  }

  private var signInAgain: (() -> Void)? {
    guard store.path == .server else { return nil }
    return { store.signInAgain() }
  }

  private var leading: SetupLeading {
    store.canGoBack ? .back(store.back) : .close(close)
  }
}
