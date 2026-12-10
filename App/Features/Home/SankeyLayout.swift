import Foundation

/// Geometry only: money is converted to floating point after the server has
/// supplied and the domain has validated every node and link amount.
///
/// Columns follow the flow: income subcategories, income, Cash Flow,
/// spending, spending subcategories. Where the money ends up (a category
/// with no subcategories, invested, surplus) always sits in the last column.
/// The first column's labels sit in a gutter on the left, the last column's
/// in one on the right. A column between them carries its labels beside the
/// bar, so it needs a wider gap after it; the Cash Flow node is not labelled
/// on the chart, as the card's figures already give its size.
struct SankeyLayout {
  struct Band {
    let source: CGPoint
    let target: CGPoint
    let thickness: CGFloat
    let sourceIndex: Int
    let targetIndex: Int
  }
  static let barWidth: CGFloat = 10
  /// The narrowest space between two columns that still shows a band's curve.
  static let minimumColumnGap: CGFloat = 56

  let frames: [CGRect]
  let bands: [Band]
  let columnCount: Int
  /// Each node's column, from 0.
  let ranks: [Int]
  /// Where each node's label is centred vertically, spread so that labels in
  /// one column never overlap.
  let labelCenters: [CGFloat]

  /// The columns, the most nodes in any one column, and whether a column
  /// between the first and last carries labels, without laying out.
  static func shape(of graph: CashFlowGraph) -> (columns: Int, rows: Int, labelledMiddle: Bool) {
    let ranks = columnRanks(of: graph)
    let columns = (ranks.max() ?? -1) + 1
    let rows = (0..<columns).map { rank in ranks.filter { $0 == rank }.count }.max() ?? 0
    let labelledMiddle = graph.nodes.indices.contains { isLabelled(graph.nodes[$0]) && ranks[$0] > 0 && ranks[$0] < columns - 1 }
    return (columns, rows, labelledMiddle)
  }

  /// Whether a node's name and amount are drawn beside it. VoiceOver reads every node.
  static func isLabelled(_ node: CashFlowGraph.Node) -> Bool { node.kind != .cashFlow }

  /// The space between columns: room for a label when a middle column has one.
  static func columnGap(labelledMiddle: Bool, labelWidth: CGFloat) -> CGFloat {
    labelledMiddle ? max(minimumColumnGap, labelWidth + 12) : minimumColumnGap
  }

  /// The width the chart needs before it has to scroll.
  static func requiredWidth(columns: Int, labelledMiddle: Bool = false, labelWidth: CGFloat) -> CGFloat {
    guard columns > 0 else { return 0 }
    return labelWidth * 2 + CGFloat(columns) * barWidth
      + CGFloat(max(0, columns - 1)) * columnGap(labelledMiddle: labelledMiddle, labelWidth: labelWidth)
  }

  /// Tall enough that every label in the fullest column has its own line.
  static func height(rows: Int, labelHeight: CGFloat) -> CGFloat {
    min(max(220, CGFloat(rows) * labelHeight + 24), 640)
  }

  init(graph: CashFlowGraph, size: CGSize, labelWidth: CGFloat = 0, labelHeight: CGFloat = 0) {
    let count = graph.nodes.count
    guard count > 0 else {
      frames = []; bands = []; columnCount = 0; ranks = []; labelCenters = []; return
    }
    let ranks = Self.columnRanks(of: graph)
    self.ranks = ranks
    let columns = (ranks.max() ?? 0) + 1
    columnCount = columns
    let values = graph.nodes.map { CGFloat(NSDecimalNumber(decimal: $0.value).doubleValue) }
    let groups = (0..<columns).map { rank in graph.nodes.indices.filter { ranks[$0] == rank } }
    let top: CGFloat = 8
    let height = max(0, size.height - top * 2)
    let gap = min(14, height * 0.3 / CGFloat(max(1, (groups.map(\.count).max() ?? 1) - 1)))
    let scales: [CGFloat] = groups.map { group in
      let room: CGFloat = max(0, height - gap * CGFloat(max(0, group.count - 1)))
      let total: CGFloat = group.reduce(CGFloat.zero) { $0 + values[$1] }
      return total > 0 ? room / total : 0
    }
    let scale = scales.min() ?? 0
    let left = labelWidth
    let span: CGFloat = max(0, size.width - labelWidth * 2 - Self.barWidth)
    var frames = Array(repeating: CGRect.zero, count: count)
    for (rank, group) in groups.enumerated() {
      let bars: CGFloat = group.reduce(CGFloat.zero) { $0 + values[$1] * scale }
      let used: CGFloat = bars + gap * CGFloat(max(0, group.count - 1))
      var y: CGFloat = (size.height - used) / 2
      let fraction: CGFloat = columns > 1 ? CGFloat(rank) / CGFloat(columns - 1) : 0.5
      let x: CGFloat = left + fraction * span
      for index in group {
        frames[index] = CGRect(x: x, y: y, width: Self.barWidth, height: values[index] * scale)
        y += frames[index].height + gap
      }
    }
    self.frames = frames

    var centers = frames.map(\.midY)
    for group in groups {
      let spread = Self.spread(group.map { frames[$0].midY }, spacing: labelHeight,
        within: (labelHeight / 2)...max(labelHeight / 2, size.height - labelHeight / 2))
      for (index, y) in zip(group, spread) { centers[index] = y }
    }
    labelCenters = centers

    var sourceOffsets = Array(repeating: CGFloat.zero, count: count)
    var targetOffsets = sourceOffsets
    bands = graph.links.map { link in
      let thickness = CGFloat(NSDecimalNumber(decimal: link.value).doubleValue) * scale
      let source = frames[link.source], target = frames[link.target]
      let band = Band(source: CGPoint(x: source.maxX, y: source.minY + sourceOffsets[link.source] + thickness / 2),
        target: CGPoint(x: target.minX, y: target.minY + targetOffsets[link.target] + thickness / 2),
        thickness: thickness, sourceIndex: link.source, targetIndex: link.target)
      sourceOffsets[link.source] += thickness; targetOffsets[link.target] += thickness
      return band
    }
  }

  /// The graph without subcategories: only the nodes that send to or take
  /// from Cash Flow directly. Nothing is added up; a category's node already
  /// carries its subcategories. Nil when the graph has nothing to drop.
  static func topLevel(of graph: CashFlowGraph) -> CashFlowGraph? {
    guard let center = graph.nodes.firstIndex(where: { $0.kind == .cashFlow }) else { return nil }
    let direct = Set(graph.links.flatMap { link in
      link.source == center || link.target == center ? [link.source, link.target] : []
    })
    guard direct.count < graph.nodes.count else { return nil }
    let kept = graph.nodes.indices.filter(direct.contains)
    let newIndex = Dictionary(uniqueKeysWithValues: kept.enumerated().map { ($1, $0) })
    let links = graph.links.compactMap { link -> CashFlowGraph.Link? in
      guard let source = newIndex[link.source], let target = newIndex[link.target] else { return nil }
      return .init(source: source, target: target, value: link.value, percentage: link.percentage)
    }
    return try? CashFlowGraph(income: graph.income, spending: graph.spending, netSavings: graph.netSavings,
      invested: graph.invested, nodes: kept.map { graph.nodes[$0] }, links: links)
  }

  /// Moves positions apart, keeping their order, until neighbours are at
  /// least `spacing` apart, staying inside `bounds` where there is room.
  static func spread(_ positions: [CGFloat], spacing: CGFloat, within bounds: ClosedRange<CGFloat>) -> [CGFloat] {
    guard !positions.isEmpty, spacing > 0 else { return positions }
    let order = positions.indices.sorted { positions[$0] < positions[$1] }
    var placed = order.map { positions[$0] }
    placed[0] = max(placed[0], bounds.lowerBound)
    for index in placed.indices.dropFirst() { placed[index] = max(placed[index], placed[index - 1] + spacing) }
    if let last = placed.last, last > bounds.upperBound {
      placed[placed.count - 1] = bounds.upperBound
      for index in placed.indices.dropLast().reversed() {
        placed[index] = min(placed[index], placed[index + 1] - spacing)
      }
    }
    var result = positions
    for (slot, original) in order.enumerated() { result[original] = placed[slot] }
    return result
  }

  private static func columnRanks(of graph: CashFlowGraph) -> [Int] {
    let count = graph.nodes.count
    var ranks = Array(repeating: 0, count: count)
    var indegree = Array(repeating: 0, count: count)
    var outgoing = Array(repeating: [Int](), count: count)
    for link in graph.links { indegree[link.target] += 1; outgoing[link.source].append(link.target) }
    var queue = graph.nodes.indices.filter { indegree[$0] == 0 }
    var cursor = 0
    while cursor < queue.count {
      let source = queue[cursor]
      for target in outgoing[source] {
        ranks[target] = max(ranks[target], ranks[source] + 1)
        indegree[target] -= 1
        if indegree[target] == 0 { queue.append(target) }
      }
      cursor += 1
    }
    // Where money ends up lines up on the right, however short its path.
    let last = ranks.max() ?? 0
    for index in ranks.indices where outgoing[index].isEmpty && graph.links.contains(where: { $0.target == index }) {
      ranks[index] = last
    }
    return ranks
  }
}
