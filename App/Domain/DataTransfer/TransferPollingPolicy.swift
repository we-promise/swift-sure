/// How long to keep asking Sure whether an export or import has finished.
/// The wait is injected, so tests never sleep and a cancelled task stops at once.
struct TransferPollingPolicy {
  var maximumAttempts: Int
  var delay: Duration
  var backoffMultiplier: Int = 1
  var maximumDelay: Duration = .seconds(10)
  var sleep: (Duration) async throws -> Void

  func delay(beforeAttempt attempt: Int) -> Duration {
    var result = delay
    for _ in 1..<max(1, attempt) { result = min(maximumDelay, result * max(1, backoffMultiplier)) }
    return result
  }

  /// About two minutes: 2, 4, 8, then 10 seconds apart.
  static var live: TransferPollingPolicy {
    TransferPollingPolicy(
      maximumAttempts: 14,
      delay: .seconds(2),
      backoffMultiplier: 2,
      sleep: { delay in try await Task.sleep(for: delay) }
    )
  }
}
