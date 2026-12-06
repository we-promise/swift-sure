import Foundation

enum MobileSSOResult: Equatable, Sendable {
  case authenticated(PasskeyOAuthTokens, deviceID: String)
  case onboarding(MobileSSOOnboardingContext)
}

@MainActor
protocol MobileSSOAuthenticating {
  func signIn(
    email: String,
    password: String,
    otpCode: String?,
    serverURL: String
  ) async throws -> MobileSSOResult

  func signIn(
    provider: SSOProvider,
    serverURL: String
  ) async throws -> MobileSSOResult

  func signUp(_ details: SignUpDetails, serverURL: String) async throws -> MobileSSOResult

  func linkAccount(
    linkingCode: String,
    email: String,
    password: String,
    serverURL: String
  ) async throws -> MobileSSOResult

  func createAccount(
    linkingCode: String,
    firstName: String?,
    lastName: String?,
    serverURL: String
  ) async throws -> MobileSSOResult
}

extension MobileSSOAuthenticating {
  func signIn(
    email: String,
    password: String,
    otpCode: String? = nil,
    serverURL: String
  ) async throws -> MobileSSOResult {
    throw MobileSSOError.couldNotStart
  }

  func signUp(_ details: SignUpDetails, serverURL: String) async throws -> MobileSSOResult {
    throw MobileSSOError.couldNotStart
  }

  func linkAccount(
    linkingCode: String,
    email: String,
    password: String,
    serverURL: String
  ) async throws -> MobileSSOResult {
    throw MobileSSOError.couldNotStart
  }

  func createAccount(
    linkingCode: String,
    firstName: String?,
    lastName: String?,
    serverURL: String
  ) async throws -> MobileSSOResult {
    throw MobileSSOError.couldNotStart
  }
}

@MainActor
struct UnavailableMobileSSOAuthenticator: MobileSSOAuthenticating {
  func signIn(
    provider: SSOProvider,
    serverURL: String
  ) async throws -> MobileSSOResult {
    throw MobileSSOError.couldNotStart
  }
}
