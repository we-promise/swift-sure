import Foundation
import SureKit

actor MobileSSOHTTPClient {
  private var dataTransport: any HTTPDataTransport

  init(dataTransport: any HTTPDataTransport) {
    self.dataTransport = dataTransport
  }

  func login(
    email: String,
    password: String,
    otpCode: String? = nil,
    device: MobileDeviceInformation,
    server: OAuthServerURL
  ) async throws -> PasskeyOAuthTokens {
    try await tokens(
      request: jsonRequest(
        url: server.appending(path: "api/v1/auth/login"),
        body: MobileLoginRequest(email: email, password: password, otpCode: otpCode, device: device)
      )
    )
  }

  func exchange(code: String, server: OAuthServerURL) async throws -> PasskeyOAuthTokens {
    try await tokens(
      request: jsonRequest(
        url: server.appending(path: "api/v1/auth/sso_exchange"),
        body: SSOExchangeRequest(code: code)
      )
    )
  }

  func refresh(
    refreshToken: String,
    deviceID: String,
    server: OAuthServerURL
  ) async throws -> PasskeyOAuthTokens {
    try await tokens(
      request: jsonRequest(
        url: server.appending(path: "api/v1/auth/refresh"),
        body: MobileRefreshRequest(
          refreshToken: refreshToken,
          device: MobileRefreshDevice(deviceID: deviceID)
        )
      )
    )
  }

  /// `POST /api/v1/auth/signup`. Sure answers 201 with the same tokens a login
  /// returns, 422 when the details are not accepted, and 403 when it wants an
  /// invite code it was not given or did not recognise.
  func signUp(
    _ details: SignUpDetails,
    device: MobileDeviceInformation,
    server: OAuthServerURL
  ) async throws -> PasskeyOAuthTokens {
    try await tokens(
      request: jsonRequest(
        url: server.appending(path: "api/v1/auth/signup"),
        body: MobileSignUpRequest(
          user: MobileSignUpUser(
            email: details.email, password: details.password,
            firstName: details.firstName, lastName: details.lastName
          ),
          device: device,
          inviteCode: details.inviteCode
        )
      ),
      failure: { status, data in
        switch status {
        case 422: .rejected(Self.validationMessages(in: data))
        case 403: .inviteCodeRequired
        default: nil
        }
      }
    )
  }

  /// `POST /api/v1/auth/sso_link`: signs in to an existing account and ties
  /// the single sign-on behind the linking code to it. The request has no
  /// field for an authenticator code, so an account that needs one cannot be
  /// linked from here.
  func linkAccount(
    linkingCode: String,
    email: String,
    password: String,
    server: OAuthServerURL
  ) async throws -> PasskeyOAuthTokens {
    try await tokens(
      request: jsonRequest(
        url: server.appending(path: "api/v1/auth/sso_link"),
        body: SSOLinkRequest(linkingCode: linkingCode, email: email, password: password)
      ),
      failure: { status, data in
        switch status {
        case 400: .linkExpired
        case 401: Self.requiresSecondFactor(data) ? .linkNeedsSecondFactor : .linkRejected
        case 403: .linkUnavailable
        default: nil
        }
      }
    )
  }

  /// `POST /api/v1/auth/sso_create_account`: makes a new account for the
  /// single sign-on behind the linking code.
  func createAccount(
    linkingCode: String,
    firstName: String?,
    lastName: String?,
    server: OAuthServerURL
  ) async throws -> PasskeyOAuthTokens {
    try await tokens(
      request: jsonRequest(
        url: server.appending(path: "api/v1/auth/sso_create_account"),
        body: SSOCreateAccountRequest(linkingCode: linkingCode, firstName: firstName, lastName: lastName)
      ),
      failure: { status, data in
        switch status {
        case 400, 401: .linkExpired
        case 403: .accountCreationUnavailable
        case 422: .rejected(Self.validationMessages(in: data))
        default: nil
        }
      }
    )
  }

  private static func requiresSecondFactor(_ data: Data) -> Bool {
    (try? JSONDecoder().decode(MobileAuthenticationErrorResponse.self, from: data))?.mfaRequired == true
  }

  /// The server's own sentences for what it did not accept. The server is
  /// untrusted input: a few short lines at most, and never anything else from
  /// the response.
  private static func validationMessages(in data: Data) -> [String] {
    guard let response = try? JSONDecoder().decode(MobileValidationErrorResponse.self, from: data) else { return [] }
    let messages: [String]
    if let errors = response.errors, !errors.isEmpty {
      messages = errors
    } else if case .messages(let details)? = response.details, !details.isEmpty {
      messages = details
    } else {
      messages = [response.message].compactMap { $0 }
    }
    return messages
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
      .prefix(3)
      .map { String($0.prefix(160)) }
  }

  private func jsonRequest<Body: Encodable>(url: URL, body: Body) -> URLRequest {
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try? JSONEncoder().encode(body)
    return request
  }

  private func tokens(
    request: URLRequest,
    failure: (Int, Data) -> MobileSSOError? = { _, _ in nil }
  ) async throws -> PasskeyOAuthTokens {
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await dataTransport.data(for: request)
    } catch is CancellationError {
      throw CancellationError()
    } catch let error as URLError where error.code == .cancelled {
      throw CancellationError()
    } catch let error as URLError where error.code == .timedOut {
      throw MobileSSOError.timedOut
    } catch {
      throw MobileSSOError.transport
    }
    guard let response = response as? HTTPURLResponse else {
      throw MobileSSOError.invalidCallback
    }
    if let intercepted = InterceptedAnswer(response, requestURL: request.url) {
      throw MobileSSOError.intercepted(intercepted)
    }
    guard 200..<300 ~= response.statusCode else {
      if let documented = failure(response.statusCode, data) { throw documented }
      if let authenticationError = try? JSONDecoder().decode(
        MobileAuthenticationErrorResponse.self,
        from: data
      ), authenticationError.mfaRequired == true {
        throw MobileSSOError.mfaRequired
      }
      throw MobileSSOError.server(response.statusCode)
    }
    do {
      return try JSONDecoder().decode(PasskeyOAuthTokens.self, from: data)
    } catch {
      throw MobileSSOError.invalidCallback
    }
  }
}

private struct MobileLoginRequest: Encodable {
  var email: String
  var password: String
  var otpCode: String?
  var device: MobileDeviceInformation

  enum CodingKeys: String, CodingKey {
    case email, password, device
    case otpCode = "otp_code"
  }
}

private struct MobileAuthenticationErrorResponse: Decodable {
  var mfaRequired: Bool?

  enum CodingKeys: String, CodingKey {
    case mfaRequired = "mfa_required"
  }
}

private struct SSOExchangeRequest: Encodable {
  var code: String
}

private struct MobileRefreshRequest: Encodable {
  var refreshToken: String
  var device: MobileRefreshDevice

  enum CodingKeys: String, CodingKey {
    case refreshToken = "refresh_token"
    case device
  }
}

private struct MobileRefreshDevice: Encodable {
  var deviceID: String

  enum CodingKeys: String, CodingKey {
    case deviceID = "device_id"
  }
}

private struct MobileSignUpRequest: Encodable {
  var user: MobileSignUpUser
  var device: MobileDeviceInformation
  var inviteCode: String?

  enum CodingKeys: String, CodingKey {
    case user, device
    case inviteCode = "invite_code"
  }
}

private struct MobileSignUpUser: Encodable {
  var email: String
  var password: String
  var firstName: String?
  var lastName: String?

  enum CodingKeys: String, CodingKey {
    case email, password
    case firstName = "first_name"
    case lastName = "last_name"
  }
}

private struct SSOLinkRequest: Encodable {
  var linkingCode: String
  var email: String
  var password: String

  enum CodingKeys: String, CodingKey {
    case email, password
    case linkingCode = "linking_code"
  }
}

private struct SSOCreateAccountRequest: Encodable {
  var linkingCode: String
  var firstName: String?
  var lastName: String?

  enum CodingKeys: String, CodingKey {
    case linkingCode = "linking_code"
    case firstName = "first_name"
    case lastName = "last_name"
  }
}

/// A 422 from sign-up is Sure's `ErrorResponse`; one from
/// `sso_create_account` carries `errors` alone. Every field is optional here
/// so both decode.
private struct MobileValidationErrorResponse: Decodable {
  var message: String?
  var details: ErrorDetailsDTO?
  var errors: [String]?
}
