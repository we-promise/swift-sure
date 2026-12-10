import Foundation

/// The `sankey` object of `GET /api/v1/cash_flow?include=sankey`
/// (`CashFlowSankey` in Sure's OpenAPI document). Only the by-category basis
/// is asked for; the by-account graph comes from a different query.
struct CashFlowGraphDTO: Codable {
  var basis: String
  var income: String
  var spending: String
  var netSavings: String
  /// Absent before Sure #3952; zero unless the family keeps investing out of spending.
  var invested: String?
  var nodes: [Node]
  var links: [Link]
  enum CodingKeys: String, CodingKey {
    case basis, income, spending, invested, nodes, links
    case netSavings = "net_savings"
  }
  struct Node: Codable {
    var id: String
    var name: String
    /// Kept as text so a kind this client does not know fails the graph, not the read.
    var kind: String
    var value: String
    var percentage: String
    var color: String? = nil
  }
  struct Link: Codable {
    var source: Int
    var target: Int
    var value: String
    var percentage: String
  }

  func record(currency: CurrencyCode) throws -> CashFlowGraph {
    guard basis == "net_by_category" else { throw SureAPIError.decoding }
    return try CashFlowGraph(
      income: .init(amount: CashFlowDTO.decimal(income), currency: currency),
      spending: .init(amount: CashFlowDTO.decimal(spending), currency: currency),
      netSavings: .init(amount: CashFlowDTO.decimal(netSavings), currency: currency),
      invested: .init(amount: invested.map(CashFlowDTO.decimal) ?? 0, currency: currency),
      nodes: nodes.map { node in
        guard let kind = CashFlowGraph.Kind(rawValue: node.kind) else { throw SureAPIError.decoding }
        return try .init(id: node.id, name: node.name, kind: kind, value: CashFlowDTO.decimal(node.value),
          percentage: CashFlowDTO.decimal(node.percentage), categoryColor: node.color)
      },
      links: links.map { try .init(source: $0.source, target: $0.target,
        value: CashFlowDTO.decimal($0.value), percentage: CashFlowDTO.decimal($0.percentage)) })
  }

  init(_ record: CashFlowGraph) {
    basis = "net_by_category"
    income = CashFlowDTO.string(record.income.amount)
    spending = CashFlowDTO.string(record.spending.amount)
    netSavings = CashFlowDTO.string(record.netSavings.amount)
    invested = CashFlowDTO.string(record.invested.amount)
    nodes = record.nodes.map { .init(id: $0.id, name: $0.name, kind: $0.kind.rawValue,
      value: CashFlowDTO.string($0.value), percentage: CashFlowDTO.string($0.percentage), color: $0.categoryColor) }
    links = record.links.map { .init(source: $0.source, target: $0.target,
      value: CashFlowDTO.string($0.value), percentage: CashFlowDTO.string($0.percentage)) }
  }
}

/// The graph as it sits in a cash-flow answer. A graph that cannot be read is
/// kept as absent so the month's income, spending and comparison still load:
/// the chart is an extra on that read, never a condition of it.
struct CashFlowGraphField: Codable {
  var graph: CashFlowGraphDTO?

  init(_ graph: CashFlowGraphDTO?) { self.graph = graph }

  init(from decoder: any Decoder) throws {
    graph = try? CashFlowGraphDTO(from: decoder)
  }

  func encode(to encoder: any Encoder) throws {
    if let graph { try graph.encode(to: encoder) } else {
      var container = encoder.singleValueContainer()
      try container.encodeNil()
    }
  }
}
