import Foundation

/// The signed-in user's own account: `PATCH /api/v1/auth/enable_ai`,
/// `DELETE /api/v1/users/reset`, `GET /api/v1/users/reset/status` and
/// `DELETE /api/v1/users/me`.
struct UserAccountAPIClient {
  var transport: SureAPITransport

  func enableAI() async throws -> Bool {
    try await transport.send(APIRequest<EnableAIResponseDTO>(
      method: .patch,
      pathComponents: ["api", "v1", "auth", "enable_ai"]
    )).user.aiEnabled
  }

  /// Sure queues the reset and answers at once; the job identifier it returns
  /// is informational, since progress is read for the whole household.
  func startReset() async throws {
    let response = try await transport.send(APIRequest<ResetInitiatedResponseDTO>(
      method: .delete,
      pathComponents: ["api", "v1", "users", "reset"]
    ))
    guard response.status == "queued" else { throw SureAPIError.decoding }
  }

  func resetStatus() async throws -> AccountResetStatus {
    let response = try await transport.send(APIRequest<ResetStatusResponseDTO>(
      method: .get,
      pathComponents: ["api", "v1", "users", "reset", "status"]
    ))
    guard ["complete", "data_remaining"].contains(response.status),
          response.counts.values.allSatisfy({ $0 >= 0 }) else {
      throw SureAPIError.decoding
    }
    // `reset_complete` is the server's own verdict; the counts say how far.
    return AccountResetStatus(
      isComplete: response.resetComplete,
      remaining: response.counts.values.reduce(0, +)
    )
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

private struct ResetInitiatedResponseDTO: Decodable {
  var message: String
  var status: String
  var jobID: String
  var familyID: UUID
  var statusURL: String

  enum CodingKeys: String, CodingKey {
    case message, status
    case jobID = "job_id"
    case familyID = "family_id"
    case statusURL = "status_url"
  }
}

private struct ResetStatusResponseDTO: Decodable {
  var status: String
  var familyID: UUID
  var resetComplete: Bool
  /// One count for each kind of record a reset removes, by Sure's name for it.
  var counts: [String: Int]

  enum CodingKeys: String, CodingKey {
    case status, counts
    case familyID = "family_id"
    case resetComplete = "reset_complete"
  }
}

private struct SuccessMessageDTO: Decodable {
  var message: String
}
