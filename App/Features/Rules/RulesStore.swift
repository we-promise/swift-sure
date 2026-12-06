import Foundation
import Observation

/// Sure's rules and when they ran. Read-only: rules are made in Sure on the web.
@MainActor
@Observable
final class RulesStore {
  enum State: Equatable {
    case idle
    case loading
    case loaded([TransactionRule])
    case failed(String)
  }

  /// Whose runs: every rule's, or one rule's.
  enum RunsScope: Hashable {
    case all
    case rule(UUID)
  }

  enum RunsState: Equatable {
    case loading
    case loaded([TransactionRuleRun])
    case failed(String)
  }

  private(set) var state: State = .idle
  private(set) var runs: [RunsScope: RunsState] = [:]
  /// Names Sure gave for the categories, merchants and tags rules refer to.
  private var fetchedNames: [UUID: String] = [:]

  private let client: any RulesClient
  private let accountsProvider: () -> [FinanceAccount]
  private var generation = 0

  init(client: any RulesClient, accounts: @escaping () -> [FinanceAccount] = { [] }) {
    self.client = client
    accountsProvider = accounts
  }

  var rules: [TransactionRule] {
    if case .loaded(let rules) = state { return rules }
    return []
  }

  /// Every name a rule's wording can use: Sure's lists plus the accounts
  /// already on the device.
  var names: [UUID: String] {
    var names = fetchedNames
    for account in accountsProvider() { names[account.id] = account.name }
    return names
  }

  func rule(_ id: UUID) -> TransactionRule? { rules.first { $0.id == id } }

  /// Forgets everything, for when the Sure session changes.
  func reset() {
    generation &+= 1
    state = .idle
    runs = [:]
    fetchedNames = [:]
  }

  func load() async {
    let request = generation
    let hadRules = if case .loaded = state { true } else { false }
    if !hadRules { state = .loading }
    do {
      let rules = try await client.fetchRules()
      guard request == generation else { return }
      // Without names a rule is still worded, only less exactly, so a failed
      // lookup does not hide the rules.
      let names: [UUID: String]?
      do {
        names = try await client.fetchRuleNames()
      } catch {
        if DataFailure(error) == .cancelled { throw error }
        names = nil
      }
      guard request == generation else { return }
      if let names { fetchedNames = names }
      state = .loaded(Self.sorted(rules, names: self.names))
    } catch {
      guard request == generation else { return }
      let failure = DataFailure(error)
      if failure == .cancelled {
        if !hadRules { state = .idle }
      } else if !hadRules {
        // A failed refresh keeps the rules already shown.
        state = .failed(failure.localizedDescription)
      }
    }
  }

  /// Reads one rule again and puts the answer in its place in the list.
  func refresh(_ id: UUID) async {
    let request = generation
    guard let rule = try? await client.fetchRule(id: id), request == generation,
          case .loaded(var rules) = state,
          let index = rules.firstIndex(where: { $0.id == id }) else { return }
    rules[index] = rule
    state = .loaded(rules)
  }

  func loadRuns(_ scope: RunsScope) async {
    let request = generation
    let hadRuns = if case .loaded = runs[scope] { true } else { false }
    if !hadRuns { runs[scope] = .loading }
    let ruleID: UUID? = if case .rule(let id) = scope { id } else { nil }
    do {
      let list = try await client.fetchRuleRuns(ruleID: ruleID)
      guard request == generation else { return }
      // Newest first, whatever order the pages came in.
      runs[scope] = .loaded(list.sorted { ($0.executedAt, $0.id.uuidString) > ($1.executedAt, $1.id.uuidString) })
    } catch {
      guard request == generation else { return }
      let failure = DataFailure(error)
      if failure == .cancelled {
        if !hadRuns { runs[scope] = nil }
      } else if !hadRuns {
        runs[scope] = .failed(failure.localizedDescription)
      }
    }
  }

  /// Rules that are on first, then by what they are called.
  private static func sorted(_ rules: [TransactionRule], names: [UUID: String]) -> [TransactionRule] {
    rules.sorted {
      let first = RuleWording.title($0, names: names)
      let second = RuleWording.title($1, names: names)
      return ($0.isActive ? 0 : 1, first.lowercased(), $0.id.uuidString)
        < ($1.isActive ? 0 : 1, second.lowercased(), $1.id.uuidString)
    }
  }
}
