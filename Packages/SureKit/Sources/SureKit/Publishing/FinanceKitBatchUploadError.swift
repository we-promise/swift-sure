/// A batch transport failure, paired with the server's protocol error code when
/// the response carried one.
///
/// The kind is the client's own classification of the status code; `code` is the
/// verbatim `{"error": "<code>"}` body from
/// `Api::V1::Financekit::BatchesController#protocol_error`. Keeping them apart
/// means a new server code reaches the caller without the client having to know
/// it in advance.
public struct FinanceKitBatchUploadError: Error, Equatable, Sendable {
  public enum Kind: Equatable, Sendable {
    case authentication
    case authorization
    case conflict
    case invalidResponse
    case publisherRevoked
    case rateLimited(retryAfter: Int?)
    case rejected
    case server(Int)
    case tooLarge
    /// Something in front of Sure answered instead of Sure.
    case intercepted(InterceptedAnswer)
  }

  public var kind: Kind
  public var code: String?

  public init(kind: Kind, code: String? = nil) {
    self.kind = kind
    self.code = code
  }

  public static let publisherUnauthorized = FinanceKitBatchUploadError(kind: .authentication, code: "publisher_unauthorized")
  public static let authentication = FinanceKitBatchUploadError(kind: .authentication)
  public static let authorization = FinanceKitBatchUploadError(kind: .authorization)
  public static let conflict = FinanceKitBatchUploadError(kind: .conflict)
  public static let invalidResponse = FinanceKitBatchUploadError(kind: .invalidResponse)
  public static let publisherRevoked = FinanceKitBatchUploadError(kind: .publisherRevoked)
  public static let rejected = FinanceKitBatchUploadError(kind: .rejected)
  public static let tooLarge = FinanceKitBatchUploadError(kind: .tooLarge)

  public static func rateLimited(retryAfter: Int?) -> Self {
    FinanceKitBatchUploadError(kind: .rateLimited(retryAfter: retryAfter))
  }

  public static func server(_ status: Int) -> Self {
    FinanceKitBatchUploadError(kind: .server(status))
  }
}
