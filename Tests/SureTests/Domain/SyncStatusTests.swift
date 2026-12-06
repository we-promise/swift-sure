import Foundation
import Testing
@testable import Sure

@Suite struct SyncStatusTests {
  private let early = Date(timeIntervalSince1970: 1_000)
  private let late = Date(timeIntervalSince1970: 2_000)

  @Test func everyReadBackIsCurrent() {
    let status = SyncStatus.resolve([
      .init(hasValue: true, failure: nil, fetchedAt: late),
      .init(hasValue: true, failure: nil, fetchedAt: early)
    ])
    #expect(status == .current)
  }

  @Test func freshCacheHitIsNotOffline() {
    // A cached read with no failure is the latest answer, not a problem.
    #expect(SyncStatus.resolve([.init(hasValue: true, failure: nil, fetchedAt: early)]) == .current)
  }

  @Test func failureWithNothingShownIsLeftToTheScreen() {
    let status = SyncStatus.resolve([
      .init(hasValue: false, failure: .offline, fetchedAt: nil),
      .init(hasValue: true, failure: nil, fetchedAt: late)
    ])
    #expect(status == .current)
  }

  @Test func cancelledIsNotAProblem() {
    #expect(SyncStatus.resolve([.init(hasValue: true, failure: .cancelled, fetchedAt: early)]) == .current)
  }

  @Test func offlineCarriesTheOldestShownData() {
    let status = SyncStatus.resolve([
      .init(hasValue: true, failure: .offline, fetchedAt: late),
      .init(hasValue: true, failure: .offline, fetchedAt: early),
      .init(hasValue: true, failure: nil, fetchedAt: Date(timeIntervalSince1970: 500))
    ])
    #expect(status == .offline(since: early))
  }

  @Test func serverFailureIsBehind() {
    let status = SyncStatus.resolve([.init(hasValue: true, failure: .server, fetchedAt: early)])
    #expect(status == .behind(since: early))
  }

  @Test func signInOutranksEverything() {
    let status = SyncStatus.resolve([
      .init(hasValue: true, failure: .offline, fetchedAt: early),
      .init(hasValue: true, failure: .subscription, fetchedAt: early),
      .init(hasValue: true, failure: .authentication, fetchedAt: early)
    ])
    #expect(status == .signInNeeded)
  }

  @Test func pausedOutranksOffline() {
    let status = SyncStatus.resolve([
      .init(hasValue: true, failure: .offline, fetchedAt: late),
      .init(hasValue: true, failure: .subscription, fetchedAt: early)
    ])
    #expect(status == .paused(since: early))
  }

  @Test func onlyRetryableProblemsOfferRetry() {
    #expect(SyncStatus.offline(since: nil).canRetry)
    #expect(SyncStatus.behind(since: nil).canRetry)
    #expect(!SyncStatus.paused(since: nil).canRetry)
    #expect(!SyncStatus.signInNeeded.canRetry)
  }
}
