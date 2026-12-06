import Testing
@testable import Sure

@Suite("Transfer polling policy")
struct TransferPollingPolicyTests {
  @Test("Waits grow by the multiplier up to the longest wait")
  func backoff() {
    let policy = TransferPollingPolicy(
      maximumAttempts: 5, delay: .seconds(2), backoffMultiplier: 2, maximumDelay: .seconds(10), sleep: { _ in }
    )
    #expect((1...5).map { policy.delay(beforeAttempt: $0) } == [.seconds(2), .seconds(4), .seconds(8), .seconds(10), .seconds(10)])
    #expect(policy.delay(beforeAttempt: 0) == .seconds(2))
  }

  @Test("Without a multiplier every wait is the same")
  func fixed() {
    let policy = TransferPollingPolicy(maximumAttempts: 3, delay: .seconds(1), sleep: { _ in })
    #expect((1...3).map { policy.delay(beforeAttempt: $0) } == [.seconds(1), .seconds(1), .seconds(1)])
  }

  @Test("The live policy is bounded")
  func live() {
    let policy = TransferPollingPolicy.live
    let total = (1...policy.maximumAttempts).reduce(Duration.zero) { $0 + policy.delay(beforeAttempt: $1) }
    #expect(policy.maximumAttempts == 14)
    #expect(total == .seconds(124))
  }
}
