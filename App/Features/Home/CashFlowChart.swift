import SwiftUI

/// Sure's cash-flow graph drawn as a Sankey: income on the left, through the
/// month's cash flow, out to spending, investing and what was left.
///
/// It fits the card when the card is wide enough for its columns and their
/// labels. A narrower card (a phone) draws categories without their
/// subcategories, and only when even that does not fit, as with very large
/// text, does the chart scroll sideways, in a strip that does not change tabs.
struct CashFlowChart: View {
  let graph: CashFlowGraph

  @ScaledMetric(relativeTo: .caption) private var labelWidth: CGFloat = 84
  @ScaledMetric(relativeTo: .caption) private var labelHeight: CGFloat = 34

  @State private var width: CGFloat = 0

  var body: some View {
    let shown = shownGraph
    let shape = SankeyLayout.shape(of: shown)
    let height = SankeyLayout.height(rows: shape.rows, labelHeight: labelHeight)
    let required = requiredWidth(shown)
    Group {
      if width == 0 {
        Color.clear
      } else if required > width {
        ScrollView(.horizontal) {
          diagram(shown, size: CGSize(width: required, height: height))
        }
        .scrollIndicators(.visible)
        .excludingTabSwipes()
      } else {
        diagram(shown, size: CGSize(width: width, height: height))
      }
    }
    .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    .accessibilityRepresentation {
      VStack(alignment: .leading) {
        ForEach(graph.nodes) { node in
          Text("\(node.name), \(Self.kindLabel(node.kind)), \(money(node.value))")
        }
      }
    }
  }

  /// Subcategories are drawn only where they fit beside their categories;
  /// a narrow card shows the categories alone rather than scroll. VoiceOver
  /// always reads every node.
  private var shownGraph: CashFlowGraph {
    guard width > 0, requiredWidth(graph) > width, let topLevel = SankeyLayout.topLevel(of: graph) else {
      return graph
    }
    return topLevel
  }

  private func requiredWidth(_ graph: CashFlowGraph) -> CGFloat {
    let shape = SankeyLayout.shape(of: graph)
    return SankeyLayout.requiredWidth(columns: shape.columns, labelledMiddle: shape.labelledMiddle,
      labelWidth: labelWidth)
  }

  private func diagram(_ graph: CashFlowGraph, size: CGSize) -> some View {
    let layout = SankeyLayout(graph: graph, size: size, labelWidth: labelWidth, labelHeight: labelHeight)
    let lastColumn = layout.columnCount - 1
    return ZStack(alignment: .topLeading) {
      Canvas { context, _ in
        for band in layout.bands {
          var path = Path()
          path.move(to: band.source)
          let middle = (band.source.x + band.target.x) / 2
          path.addCurve(to: band.target, control1: CGPoint(x: middle, y: band.source.y),
            control2: CGPoint(x: middle, y: band.target.y))
          context.stroke(path, with: .linearGradient(
            Gradient(colors: [color(graph.nodes[band.sourceIndex]).opacity(0.28),
              color(graph.nodes[band.targetIndex]).opacity(0.28)]),
            startPoint: band.source, endPoint: band.target),
            lineWidth: max(1, band.thickness))
        }
        for (index, frame) in layout.frames.enumerated() {
          context.fill(Path(roundedRect: frame.insetBy(dx: 0, dy: frame.height > 2 ? 0.5 : 0), cornerRadius: 2),
            with: .color(color(graph.nodes[index])))
        }
      }
      ForEach(Array(graph.nodes.enumerated()).filter { SankeyLayout.isLabelled($0.element) },
              id: \.element.id) { index, node in
        let frame = layout.frames[index]
        let rank = layout.ranks[index]
        let placement: Placement = rank == 0 && lastColumn > 0 ? .leading : rank == lastColumn ? .trailing : .inside
        label(for: node, placement: placement)
          .frame(width: labelWidth - 6, alignment: placement == .leading ? .trailing : .leading)
          .position(x: placement == .leading ? frame.minX - labelWidth / 2
                      : frame.maxX + labelWidth / 2,
                    y: layout.labelCenters[index])
      }
    }
    .frame(width: size.width, height: size.height)
  }

  private enum Placement { case leading, inside, trailing }

  private func label(for node: CashFlowGraph.Node, placement: Placement) -> some View {
    VStack(alignment: placement == .leading ? .trailing : .leading, spacing: 0) {
      Text(node.name)
        .font(SureTheme.font(12, .semibold, relativeTo: .caption))
        .foregroundStyle(SureTheme.text)
      Text(money(node.value))
        .font(SureTheme.font(12, relativeTo: .caption))
        .foregroundStyle(SureTheme.muted)
        .monospacedDigit()
        .amountPrivacy()
    }
    .lineLimit(1)
    .padding(.horizontal, placement == .inside ? 4 : 0)
    .background {
      if placement == .inside {
        RoundedRectangle(cornerRadius: 4).fill(SureTheme.surface.opacity(0.88))
      }
    }
  }

  private func money(_ amount: Decimal) -> String {
    FinanceFormatters.currency(DecimalMoney(amount: amount, currency: graph.income.currency))
  }

  private func color(_ node: CashFlowGraph.Node) -> Color {
    if let color = Self.categoryColor(node.categoryColor) { return color }
    return switch node.kind {
    case .income, .surplus: SureTheme.positive
    case .deficit: SureTheme.negative
    case .expense, .cashFlow, .invested: SureTheme.muted
    }
  }

  /// Sure sends each category's own colour as CSS: a hex value, or one of
  /// its theme variables for the structural nodes. Anything else falls back
  /// to the node's kind.
  static func categoryColor(_ value: String?) -> Color? {
    guard let value else { return nil }
    switch value {
    case "var(--color-success)": return SureTheme.positive
    case "var(--color-destructive)": return SureTheme.negative
    case "var(--color-gray-400)", "var(--color-gray-500)": return SureTheme.muted
    default: break
    }
    guard value.hasPrefix("#"), value.count == 7,
          let rgb = UInt32(value.dropFirst(), radix: 16) else { return nil }
    return Color(.sRGB, red: Double((rgb >> 16) & 255) / 255,
      green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255, opacity: 1)
  }

  static func kindLabel(_ kind: CashFlowGraph.Kind) -> String {
    switch kind {
    case .income: String(localized: "Income")
    case .expense: String(localized: "Spending")
    case .cashFlow: String(localized: "Cash flow")
    case .surplus: String(localized: "Left over")
    case .deficit: String(localized: "Overspent")
    case .invested: String(localized: "Invested")
    }
  }
}
