import Foundation
import Testing
@testable import Sure

@MainActor
@Suite("Rules store")
struct RulesStoreTests {
  private static func id(_ number: Int) -> UUID {
    UUID(uuidString: "00000000-0000-4000-8000-\(String(format: "%012d", number))")!
  }

  private static func rule(_ number: Int, _ name: String?, active: Bool = true, category: UUID? = nil) -> TransactionRule {
    TransactionRule(
      id: id(number), name: name, isActive: active, effectiveDate: nil,
      conditions: [TransactionRuleCondition(id: id(number + 100), kind: "transaction_name", comparison: "like",
                                            value: "Uber", subConditions: [])],
      actions: [TransactionRuleAction(id: id(number + 200), kind: "set_transaction_category",
                                      value: category?.uuidString.lowercased())]
    )
  }

  private static func run(_ number: Int, rule: Int, at seconds: TimeInterval) -> TransactionRuleRun {
    TransactionRuleRun(
      id: id(number), ruleID: id(rule), ruleName: "Rides", trigger: .scheduled, outcome: .success,
      transactionsQueued: 1, transactionsProcessed: 1, transactionsModified: 1,
      executedAt: Date(timeIntervalSince1970: seconds), errorMessage: nil
    )
  }

  @Test("Loading shows rules that are on first, then by what they are called, with names to word them")
  func load() async {
    let client = RulesClientFake()
    client.rules = [.success([
      Self.rule(1, "Zoo", active: true), Self.rule(2, "Alpha", active: false),
      Self.rule(3, nil, category: Self.id(900)), Self.rule(4, "beta")
    ])]
    client.names = .success([Self.id(900): "Transport"])
    var account = testReadAccount
    account.id = Self.id(950)
    account.name = "Checking"
    let store = RulesStore(client: client, accounts: { [account] })
    #expect(store.state == .idle)
    await store.load()

    // The unnamed rule sorts by its sentence, "If the name…".
    #expect(store.rules.map(\.id) == [Self.id(4), Self.id(3), Self.id(1), Self.id(2)])
    #expect(store.names == [Self.id(900): "Transport", Self.id(950): "Checking"])
    #expect(store.rule(Self.id(3)) == Self.rule(3, nil, category: Self.id(900)))
    #expect(store.rule(Self.id(99)) == nil)
  }

  @Test("No rules is a loaded, empty list")
  func empty() async {
    let client = RulesClientFake()
    client.rules = [.success([])]
    let store = RulesStore(client: client)
    await store.load()
    #expect(store.state == .loaded([]))
  }

  @Test("Rules still show when their names cannot be read")
  func namesFail() async {
    let client = RulesClientFake()
    client.rules = [.success([Self.rule(1, "Rides")])]
    client.names = .failure(SureAPIError.forbidden)
    let store = RulesStore(client: client)
    await store.load()
    #expect(store.rules.map(\.id) == [Self.id(1)])
    #expect(store.names.isEmpty)
  }

  @Test("A first load that fails shows the failure; a later one keeps what is shown")
  func failures() async {
    let client = RulesClientFake()
    client.rules = [.failure(SureAPIError.forbidden), .success([Self.rule(1, "Rides")]), .failure(URLError(.notConnectedToInternet))]
    let store = RulesStore(client: client)
    await store.load()
    #expect(store.state == .failed(DataFailure.authorization.localizedDescription))

    await store.load()
    await store.load()
    #expect(store.rules.map(\.id) == [Self.id(1)])
  }

  @Test("A cancelled first load goes back to idle so the screen asks again")
  func cancelled() async {
    let client = RulesClientFake()
    client.rules = [.failure(CancellationError())]
    let store = RulesStore(client: client)
    await store.load()
    #expect(store.state == .idle)
  }

  @Test("Reading one rule again puts the answer in its place; a failure leaves it")
  func refresh() async {
    let client = RulesClientFake()
    client.rules = [.success([Self.rule(1, "Rides"), Self.rule(2, "Rent")])]
    let store = RulesStore(client: client)
    await store.load()

    client.rule = .success(Self.rule(1, "Rides", active: false))
    await store.refresh(Self.id(1))
    #expect(client.ruleRequests == [Self.id(1)])
    #expect(store.rule(Self.id(1))?.isActive == false)
    // The list keeps its order: nothing jumps while the screen is open.
    #expect(store.rules.map(\.id) == [Self.id(2), Self.id(1)])

    client.rule = .failure(SureAPIError.notFound)
    await store.refresh(Self.id(1))
    #expect(store.rule(Self.id(1))?.isActive == false)
  }

  @Test("Runs load per scope, newest first")
  func runs() async {
    let client = RulesClientFake()
    client.runs = [
      .success([Self.run(1, rule: 1, at: 100), Self.run(2, rule: 1, at: 300), Self.run(3, rule: 1, at: 200)]),
      .success([])
    ]
    let store = RulesStore(client: client)
    #expect(store.runs[.rule(Self.id(1))] == nil)

    await store.loadRuns(.rule(Self.id(1)))
    await store.loadRuns(.all)
    #expect(client.runRequests == [Self.id(1), nil])
    guard case .loaded(let runs) = store.runs[.rule(Self.id(1))] else {
      Issue.record("Expected loaded runs")
      return
    }
    #expect(runs.map(\.id) == [Self.id(2), Self.id(3), Self.id(1)])
    #expect(store.runs[.all] == .loaded([]))
  }

  @Test("Runs that fail first say so; a failed refresh keeps the runs shown")
  func runFailures() async {
    let client = RulesClientFake()
    client.runs = [.failure(SureAPIError.server(500)), .success([Self.run(1, rule: 1, at: 100)]), .failure(SureAPIError.server(500))]
    let store = RulesStore(client: client)
    await store.loadRuns(.all)
    #expect(store.runs[.all] == .failed(DataFailure.server.localizedDescription))

    await store.loadRuns(.all)
    await store.loadRuns(.all)
    #expect(store.runs[.all] == .loaded([Self.run(1, rule: 1, at: 100)]))
  }

  @Test("Resetting for a new session forgets everything and drops an answer still on its way")
  func reset() async {
    let client = RulesClientFake()
    client.rules = [.success([Self.rule(1, "Rides")]), .success([Self.rule(2, "Late")])]
    client.names = .success([Self.id(900): "Transport"])
    client.runs = [.success([Self.run(1, rule: 1, at: 100)]), .success([Self.run(2, rule: 1, at: 100)])]
    let store = RulesStore(client: client)
    await store.load()
    await store.loadRuns(.all)

    store.reset()
    #expect(store.state == .idle)
    #expect(store.runs.isEmpty)
    #expect(store.names.isEmpty)

    client.beforeAnswer = { store.reset() }
    await store.load()
    await store.loadRuns(.all)
    #expect(store.state == .idle)
    #expect(store.runs.isEmpty)
  }
}

@MainActor
private final class RulesClientFake: RulesClient {
  var rules: [Result<[TransactionRule], any Error>] = []
  var rule: Result<TransactionRule, any Error> = .failure(SureAPIError.notFound)
  var runs: [Result<[TransactionRuleRun], any Error>] = []
  var names: Result<[UUID: String], any Error> = .success([:])
  var ruleRequests: [UUID] = []
  var runRequests: [UUID?] = []
  var beforeAnswer: (() -> Void)?

  func fetchRules() async throws -> [TransactionRule] {
    beforeAnswer?()
    return try rules.removeFirst().get()
  }

  func fetchRule(id: UUID) async throws -> TransactionRule {
    ruleRequests.append(id)
    return try rule.get()
  }

  func fetchRuleRuns(ruleID: UUID?) async throws -> [TransactionRuleRun] {
    runRequests.append(ruleID)
    beforeAnswer?()
    return try runs.removeFirst().get()
  }

  func fetchRuleNames() async throws -> [UUID: String] { try names.get() }
}
