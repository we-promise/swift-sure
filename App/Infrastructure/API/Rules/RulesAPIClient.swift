import Foundation

/// Reads Sure's rules and their run history. The app writes neither.
struct RulesAPIClient {
  var transport: SureAPITransport

  /// Every rule, across every page.
  func fetchAll() async throws -> [TransactionRule] {
    var page = 1
    var first: RulePageMetaDTO?
    var rules: [TransactionRule] = []
    while true {
      try Task.checkCancellation()
      let response = try await transport.send(APIRequest<TransactionRuleCollectionDTO>(
        method: .get,
        pathComponents: ["api", "v1", "rules"],
        queryItems: Self.pageItems(page)
      ))
      try response.meta.validate(requestedPage: page, itemCount: response.data.count, first: first)
      first = first ?? response.meta
      rules += response.data.map(\.rule)
      guard page < response.meta.totalPages else {
        guard rules.count == response.meta.totalCount,
              Set(rules.map(\.id)).count == rules.count else { throw SureAPIError.decoding }
        return rules
      }
      page += 1
    }
  }

  func fetch(id: UUID) async throws -> TransactionRule {
    let response = try await transport.send(APIRequest<TransactionRuleResponseDTO>(
      method: .get,
      pathComponents: ["api", "v1", "rules", id.uuidString.lowercased()]
    ))
    guard response.data.id == id else { throw SureAPIError.decoding }
    return response.data.rule
  }

  /// Every run, across every page, in the order Sure lists them. Given a
  /// rule, only that rule's runs.
  func fetchRuns(ruleID: UUID? = nil) async throws -> [TransactionRuleRun] {
    var page = 1
    var first: RulePageMetaDTO?
    var runs: [TransactionRuleRun] = []
    let filter = ruleID.map { [URLQueryItem(name: "rule_id", value: $0.uuidString.lowercased())] } ?? []
    while true {
      try Task.checkCancellation()
      let response = try await transport.send(APIRequest<TransactionRuleRunCollectionDTO>(
        method: .get,
        pathComponents: ["api", "v1", "rule_runs"],
        queryItems: filter + Self.pageItems(page)
      ))
      try response.meta.validate(requestedPage: page, itemCount: response.data.count, first: first)
      first = first ?? response.meta
      runs += try response.data.map { try $0.run() }
      guard page < response.meta.totalPages else {
        guard runs.count == response.meta.totalCount,
              Set(runs.map(\.id)).count == runs.count,
              ruleID == nil || runs.allSatisfy({ $0.ruleID == ruleID }) else { throw SureAPIError.decoding }
        return runs
      }
      page += 1
    }
  }

  private static func pageItems(_ page: Int) -> [URLQueryItem] {
    [
      URLQueryItem(name: "page", value: String(page)),
      URLQueryItem(name: "per_page", value: "100")
    ]
  }
}
