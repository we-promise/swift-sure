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

  var body: some View {
    ZStack {
      SetupPlainBackground()
      step.transition(reduceMotion ? .identity : .asymmetric(
        insertion: .move(edge: store.goingBack ? .leading : .trailing),
        removal: .move(edge: store.goingBack ? .trailing : .leading)
      ))
    }
    .environment(\.hasSetupBackground, true)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .animation(reduceMotion ? nil : .smooth(duration: 0.28), value: store.step)
    // `initial`: setup reopened at launch is made before the subscription and
    // the session have loaded, and they may settle before this view is up.
    .onChange(of: subscriptionAccess.hasAccess, initial: true) { store.accessChanged() }
    .onChange(of: connection.requiresSecondFactor) { _, required in store.secondFactorRequired(required) }
    .onChange(of: connection.completedSignIns) { store.signedIn() }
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
        SetupSignInStep(connection: connection, providers: store.providers, leading: leading,
          showSignUp: store.showSignUp)
      }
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
        readItems: { store.items }, demo: store.path == .demo,
        problem: importProblem,
        retry: store.retryImport,
        retryWallet: retryWallet,
        isRetryingWallet: store.isRetryingWallet,
        signInAgain: signInAgain,
        goBack: close,
        proceed: finish
      )
    }
  }

  private var retryWallet: (() -> Void)? {
    guard store.isRetryingWallet || store.canRetryWalletSync else { return nil }
    return store.retryWalletSync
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
    guard store.canGoBack else { return .close(close) }
    return .back {
      connection.cancelAuthentication()
      store.back()
    }
  }
}

/// One cover keeps the first choice and the paid and demo paths together.
struct OnboardingCover: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  var firstRun: FirstRunStore?
  var setup: SetupStore?
  var access: SubscriptionAccessStore
  var connection: SureConnection
  var showsWalletChoice = true
  var close: () -> Void
  var finish: () -> Void

  private func setupTransition(for step: SetupStore.Step) -> AnyTransition {
    guard !reduceMotion else { return .identity }
    // Blend the two skies instead of sliding a second background over the chooser.
    return step == .subscribe ? .opacity : .move(edge: .bottom)
  }

  var body: some View {
    ZStack {
      if let setup {
        SetupView(store: setup, subscriptionAccess: access, connection: connection,
          close: close, finish: finish)
          .transition(setupTransition(for: setup.step))
          .zIndex(1)
      } else if let firstRun, !firstRun.isClosed {
        FirstRunView(store: firstRun, showsWalletChoice: showsWalletChoice)
          .transition(reduceMotion ? .identity : .opacity)
      }
    }
    .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: setup != nil)
  }
}
