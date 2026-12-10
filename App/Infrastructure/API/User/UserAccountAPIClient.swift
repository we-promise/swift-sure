import Foundation

/// The signed-in user's own account: `PATCH /api/v1/auth/enable_ai` and
/// `DELETE /api/v1/users/me`. Sure's household reset is not offered in the
/// app; it is done in Sure on the web.
struct UserAccountAPIClient {
  var transport: SureAPITransport

  func enableAI() async throws -> Bool {
    try await transport.send(APIRequest<EnableAIResponseDTO>(
      method: .patch,
      pathComponents: ["api", "v1", "auth", "enable_ai"]
    )).user.aiEnabled
  }

  func deleteAccount() async throws {
    _ = try await transport.send(APIRequest<SuccessMessageDTO>(
      method: .delete,
      pathComponents: ["api", "v1", "users", "me"]
    ))
  }
}

private struct EnableAIResponseDTO: Decodable {
  var user: User

  struct User: Decodable {
    var aiEnabled: Bool

    enum CodingKeys: String, CodingKey {
      case aiEnabled = "ai_enabled"
    }
  }
}

private struct SuccessMessageDTO: Decodable {
  var message: String
}
