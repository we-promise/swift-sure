import Foundation

/// The nodes and links of Sure's cash-flow graph that one view of the chart
/// draws: all of it, the categories without their subcategories, or one
/// category opened into its subcategories. Parts only leave nodes out; every
/// amount is Sure's, and nothing is added up here.
struct SankeyPart: Equatable {
  var nodes: [CashFlowGraph.Node]
  var links: [CashFlowGraph.Link]

  init(_ graph: CashFlowGraph) {
    nodes = graph.nodes; links = graph.links
  }

  private init(nodes: [CashFlowGraph.Node], links: [CashFlowGraph.Link]) {
    self.nodes = nodes; self.links = links
  }

  /// Only what sends to or takes from Cash Flow directly. Nil when there are
  /// no subcategories to leave out.
  static func topLevel(of graph: CashFlowGraph) -> SankeyPart? {
    guard let center = graph.nodes.firstIndex(where: { $0.kind == .cashFlow }) else { return nil }
    let direct = Set(graph.links.flatMap { link in
      link.source == center || link.target == center ? [link.source, link.target] : []
    })
    guard direct.count < graph.nodes.count else { return nil }
    return keeping(direct, of: graph)
  }

  /// A category and its subcategories, in the direction money moves: an
  /// income category's subcategories flow into it, a spending category flows
  /// out to its subcategories. Nil when the node has none.
  static func category(_ id: String, in graph: CashFlowGraph) -> SankeyPart? {
    guard let index = graph.nodes.firstIndex(where: { $0.id == id }) else { return nil }
    let children = subcategories(of: index, in: graph)
    guard !children.isEmpty else { return nil }
    return keeping(Set(children + [index]), of: graph)
  }

  /// Whether a node opens into subcategories.
  static func hasSubcategories(_ id: String, in graph: CashFlowGraph) -> Bool {
    graph.nodes.firstIndex { $0.id == id }.map { !subcategories(of: $0, in: graph).isEmpty } ?? false
  }

  /// The category a subcategory belongs to, if it is one.
  static func parent(of id: String, in graph: CashFlowGraph) -> CashFlowGraph.Node? {
    guard let index = graph.nodes.firstIndex(where: { $0.id == id }) else { return nil }
    let kind = graph.nodes[index].kind
    guard kind == .income || kind == .expense else { return nil }
    let parent = graph.links.lazy.compactMap { link -> Int? in
      if kind == .expense, link.target == index, graph.nodes[link.source].kind == .expense { return link.source }
      if kind == .income, link.source == index, graph.nodes[link.target].kind == .income { return link.target }
      return nil
    }.first
    return parent.map { graph.nodes[$0] }
  }

  private static func subcategories(of index: Int, in graph: CashFlowGraph) -> [Int] {
    let node = graph.nodes[index]
    return graph.links.compactMap { link -> Int? in
      switch node.kind {
      case .expense where link.source == index && graph.nodes[link.target].kind == .expense: link.target
      case .income where link.target == index && graph.nodes[link.source].kind == .income: link.source
      default: nil
      }
    }
  }

  private static func keeping(_ kept: Set<Int>, of graph: CashFlowGraph) -> SankeyPart {
    let order = graph.nodes.indices.filter(kept.contains)
    let newIndex = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
    let links = graph.links.compactMap { link -> CashFlowGraph.Link? in
      guard let source = newIndex[link.source], let target = newIndex[link.target] else { return nil }
      return .init(source: source, target: target, value: link.value, percentage: link.percentage)
    }
    return SankeyPart(nodes: order.map { graph.nodes[$0] }, links: links)
  }
}
