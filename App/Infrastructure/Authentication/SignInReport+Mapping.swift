import Foundation
import SureKit

extension SignInMethod {
  init(_ method: AuthenticationMethod) {
    self = switch method {
    case .apiKey: .apiKey
    case .passkey: .passkey
    case .password: .password
    case .provider: .provider
    case .signUp: .signUp
    case .linkSSO: .linkAccount
    case .createSSOAccount: .createAccount
    }
  }
}

extension SignInReport {
  /// Classifies a failed sign-in. Only the category and an HTTP status cross
  /// this boundary; the error's own text stays on the device.
  init(method: AuthenticationMethod, error: Error, isDemo: Bool) {
    let (failure, status) = Self.classify(error)
    self.init(method: SignInMethod(method), failure: failure, httpStatus: status, isDemo: isDemo)
  }

  static func classify(_ error: Error) -> (SignInFailure, Int?) {
    switch error {
    case let error as MobileSSOError:
      switch error {
      case .invalidCallback, .invalidProviderResponse: return (.invalidResponse, nil)
      case .mfaRequired, .linkRejected, .linkNeedsSecondFactor: return (.credentialsRejected, nil)
      case .providerUnavailable, .signInFailed: return (.providerFailed, nil)
      case .couldNotStart: return (.couldNotStart, nil)
      case .server(let status):
        return (status == 401 || status == 403 ? .credentialsRejected : .server, status)
      case .transport: return (.transport, nil)
      case .rejected, .inviteCodeRequired: return (.accountRejected, nil)
      case .linkExpired, .linkUnavailable, .accountCreationUnavailable: return (.linkFailed, nil)
      case .intercepted(let answer): return (SignInFailure(answer), nil)
      }
    case let error as PasskeyOAuthError:
      switch error {
      case .invalidServerURL: return (.invalidAddress, nil)
      case .invalidResponse: return (.invalidResponse, nil)
      case .couldNotStart: return (.couldNotStart, nil)
      case .randomGenerationFailed: return (.unknown, nil)
      case .missingClientRegistration: return (.registration, nil)
      case .authorizationRejected: return (.credentialsRejected, nil)
      case .rejected(let operation, let failure, let status):
        if operation == .registration { return (.registration, status) }
        if failure == .invalidGrant { return (.credentialsRejected, status) }
        return (.server, status)
      case .transport: return (.transport, nil)
      case .intercepted(let answer): return (SignInFailure(answer), nil)
      }
    case is BackendAccessError: return (.subscription, nil)
    case is CredentialRepositoryError: return (.storage, nil)
    case is SureRequestContextError: return (.invalidAddress, nil)
    case let error as URLError where error.code == .timedOut: return (.timedOut, nil)
    case is URLError: return (.transport, nil)
    default:
      return classifyData(error)
    }
  }

  /// An API key is checked with an ordinary Sure request.
  private static func classifyData(_ error: Error) -> (SignInFailure, Int?) {
    switch DataFailure(error) {
    case .authentication, .authorization: return (.credentialsRejected, nil)
    case .offline: return (.transport, nil)
    case .subscription: return (.subscription, nil)
    case .malformed: return (.invalidResponse, nil)
    case .server, .rateLimited, .unavailable: return (.server, nil)
    case .persistence, .cleanup: return (.storage, nil)
    case .signInGateway: return (.signInGateway, nil)
    case .movedAddress: return (.movedAddress, nil)
    default: return (.unknown, nil)
    }
  }
}

extension SignInFailure {
  init(_ answer: InterceptedAnswer) {
    self = switch answer {
    case .signInGateway: .signInGateway
    case .movedAddress: .movedAddress
    }
  }
}
