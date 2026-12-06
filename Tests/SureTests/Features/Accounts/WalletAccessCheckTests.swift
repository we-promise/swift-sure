import Testing
@testable import Sure

struct WalletAccessCheckTests {
  private func problem(
    wasWorking: Bool = true, _ wallet: AppleCardConnectionStore.State, accounts: Int = 2,
    sync: FinanceKitSyncStore.State = .idle
  ) -> WalletAccessCheck.Problem? {
    WalletAccessCheck.problem(wasWorking: wasWorking, wallet: wallet, accountCount: accounts, sync: sync)
  }

  @Test func walletThatNeverWorkedIsNeverAProblem() {
    #expect(problem(wasWorking: false, .denied) == nil)
    #expect(problem(wasWorking: false, .authorized, accounts: 0) == nil)
  }

  @Test func workingWalletIsNotAProblem() {
    #expect(problem(.authorized) == nil)
    #expect(problem(.authorized, sync: .active) == nil)
  }

  @Test func accessTakenAwayOrResetIsReported() {
    #expect(problem(.denied) == .turnedOff)
    #expect(problem(.ready) == .turnedOff)
  }

  @Test func everyAccountUnsharedIsReported() {
    #expect(problem(.authorized, accounts: 0) == .accountsGone)
  }

  @Test func aFailedReadIsReported() {
    #expect(problem(.failed("x")) == .unreadable)
  }

  @Test func syncThatStoppedIsReportedOnlyWhenWalletItselfIsFine() {
    #expect(problem(.authorized, sync: .failed("x")) == .syncStopped)
    #expect(problem(.authorized, sync: .repairRequired) == .syncStopped)
    #expect(problem(.denied, sync: .failed("x")) == .turnedOff)
  }

  @Test func whileStillCheckingNothingIsReported() {
    #expect(problem(.checking) == nil)
    #expect(problem(.unavailable) == nil)
  }
}
