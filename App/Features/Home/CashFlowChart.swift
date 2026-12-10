import SwiftUI

/// Sure's cash-flow graph drawn as a Sankey: income on the left, through the
/// month's cash flow, out to spending, investing and what was left.
///
/// It can be explored. Tapping a node lights up the money that passes
/// through it and says its amount and share, in Sure's own percentages. A
/// category with subcategories opens into them, and a back button returns
/// to the whole month. VoiceOver gets the same: every node is a button
/// where it is drawn.
///
/// It fits the card when the card is wide enough for its columns and their
/// labels. A narrower card (a phone) draws categories without their
/// subcategories, which open from the category instead; only when even that
/// does not fit, as with very large text, does the chart scroll sideways,
/// in a strip that does not change tabs.
///
/// Given a zoom, it is the full-screen explorer (`CashFlowExplorerView`):
/// always every subcategory, filling the screen, moved around by dragging
/// in any direction and zoomed by pinching. Zooming lays the chart out
/// again at the larger size, so text stays sharp and labels gain room.
struct CashFlowChart: View {
  let graph: CashFlowGraph
  /// Set only in the explorer; 1 fits the screen.
  var zoom: Binding<CGFloat>? = nil

  static let zoomRange: ClosedRange<CGFloat> = 1...4

  @ScaledMetric(relativeTo: .footnote) private var labelWidth: CGFloat = 100
  @ScaledMetric(relativeTo: .footnote) private var labelHeight: CGFloat = 40
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var width: CGFloat = 0
  /// The category opened into its subcategories, if any.
  @State private var openedID: String?
  @State private var selectedID: String?
  /// What the explorer's scroll view shows, padding included.
  @State private var container: CGSize = .zero
  /// What the explorer's scroll view reaches under: the Duo's side strip,
  /// the home indicator.
  @State private var safeInsets = EdgeInsets()
  @State private var scrollOffset = ScrollOffset()
  @State private var scrollPosition = ScrollPosition()
  /// A pinch in progress: how far, and where it began, as a share of the
  /// chart's width and height and as a point on the screen.
  @GestureState private var pinch: Pinch?

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if openedNode != nil {
        Button("All of the month", systemImage: "chevron.left") { open(nil) }
          .buttonStyle(PillButtonStyle())
          .accessibilityHint("Shows every category again")
          .padding(.horizontal, zoom == nil ? 0 : SureTheme.margin)
      }
      Group {
        if zoom != nil { explorerChart } else { chart }
      }
      .id(openedID)
      .transition(.opacity)
      if zoom != nil {
        // The explorer shows what is chosen over the chart, so choosing a
        // node never resizes the scroll view: a resize re-laid the chart
        // out and threw away where it was scrolled to.
      } else if let selected = selectedNode {
        detail(for: selected)
          .transition(.opacity)
      } else {
        Text(hint)
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .accessibilityHidden(true)
      }
    }
    .sensoryFeedback(.selection, trigger: selectedID)
    .onChange(of: graph) { openedID = nil; selectedID = nil }
  }

  // MARK: The chart

  private var chart: some View {
    let part = shownPart
    let shape = SankeyLayout.shape(of: part)
    let height = SankeyLayout.height(rows: shape.rows, labelHeight: labelHeight)
    let required = requiredWidth(part)
    // The width is measured from an empty frame that always takes what it
    // is offered, with the chart laid over it. Measured from the chart
    // itself, a width that was ever too wide (the Duo unfolded, then
    // folded) kept the chart that wide, and the chart kept the page wide.
    return Color.clear
      .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
      .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
      .overlay(alignment: .topLeading) {
        if width == 0 {
          EmptyView()
        } else if required > width {
          ScrollView(.horizontal) {
            diagram(part, size: CGSize(width: required, height: height))
          }
          .scrollIndicators(.hidden)
          .excludingTabSwipes()
          .frame(width: width, height: height)
        } else {
          diagram(part, size: CGSize(width: width, height: height))
        }
      }
  }

  /// The explorer: the chart fills what the screen leaves it, times the zoom,
  /// inside a view that scrolls both ways.
  private var explorerChart: some View {
    let part = shownPart
    let shape = SankeyLayout.shape(of: part)
    let scale = explorerScale
    let pads = explorerPadding
    // At 1× the chart fills what is visible of the scroll view, which on a
    // Duo excludes the toolbar's side strip. Zooming lays it out again at
    // the new size, frame by frame while pinching, so subcategories appear
    // once there is room for their labels. The size follows the zoom
    // alone: labels take only what room it leaves them, so the chart never
    // jumps wider than the fingers asked for.
    let size = CGSize(width: max(requiredWidth(part), viewport.width * scale),
      height: max(SankeyLayout.height(rows: shape.rows, labelHeight: labelHeight), viewport.height) * scale)
    return ScrollView([.horizontal, .vertical]) {
      if viewport != .zero {
        diagram(part, size: size, labelWidth: explorerLabelWidth(part, width: size.width))
          .padding(pads)
      }
    }
    .scrollPosition($scrollPosition)
    .defaultScrollAnchor(.topLeading)
    .scrollIndicators(.hidden)
    .scrollBounceBehavior(.basedOnSize, axes: [.horizontal, .vertical])
    .scrollDisabled(pinch != nil)
    // The chart runs to the screen's edges, under the Duo's side strip and
    // the home indicator, so a zoomed chart is not cut short by bare
    // bars. Padding as wide as those keeps it clear of them at 1× and when
    // scrolled to an end. Padding, not content margins: margins shift the
    // scroll offset's origin, and the pinch's arithmetic with it.
    .clipped()
    .ignoresSafeArea(edges: [.horizontal, .bottom])
    .background {
      Color.clear.onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets } action: { safeInsets = $0 }
    }
    .overlay(alignment: .bottom) {
      if let selected = selectedNode {
        detail(for: selected)
          .frame(maxWidth: .infinity, alignment: .leading)
          .cardSurface()
          .padding(.horizontal, SureTheme.margin)
          .padding(.bottom, 8)
          .transition(.opacity)
      }
    }
    .onScrollGeometryChange(for: CGSize.self) { geometry in
      CGSize(width: geometry.containerSize.width - geometry.contentInsets.leading - geometry.contentInsets.trailing,
        height: geometry.containerSize.height - geometry.contentInsets.top - geometry.contentInsets.bottom)
    } action: { _, size in container = size }
    // Kept outside SwiftUI's state so scrolling redraws nothing.
    .onScrollGeometryChange(for: CGPoint.self) { $0.contentOffset } action: { _, point in
      scrollOffset.point = point
    }
    // As the chart grows or shrinks, the point under the fingers stays
    // under them; the zoom buttons keep the middle of the screen in place.
    .onChange(of: size) { old, new in
      guard old.width > 0, old.height > 0, viewport != .zero else { return }
      // Offsets count from the padding's outer edge; shares are of the
      // chart inside it.
      let point = scrollOffset.point
      let share = pinch?.share ?? CGPoint(x: (point.x + viewport.width / 2) / old.width,
        y: (point.y + viewport.height / 2) / old.height)
      let anchor = pinch.map { CGPoint(x: $0.location.x - pads.leading, y: $0.location.y - pads.top) }
        ?? CGPoint(x: viewport.width / 2, y: viewport.height / 2)
      let target = CGPoint(x: share.x * new.width - anchor.x, y: share.y * new.height - anchor.y)
      scrollPosition.scrollTo(point: CGPoint(
        x: min(max(0, target.x), max(0, new.width - viewport.width)),
        y: min(max(0, target.y), max(0, new.height - viewport.height))))
    }
    // VoiceOver's zoom, in place of the pinch.
    .accessibilityZoomAction { action in
      guard let zoom else { return }
      let factor: CGFloat = action.direction == .zoomIn ? 1.5 : 1 / 1.5
      zoom.wrappedValue = min(max(zoom.wrappedValue * factor, Self.zoomRange.lowerBound), Self.zoomRange.upperBound)
    }
    .simultaneousGesture(
      MagnifyGesture()
        .updating($pinch) { value, pinch, _ in
          if pinch == nil {
            let point = scrollOffset.point
            pinch = Pinch(magnification: value.magnification, location: value.startLocation,
              share: CGPoint(x: size.width > 0 ? (point.x + value.startLocation.x - pads.leading) / size.width : 0,
                y: size.height > 0 ? (point.y + value.startLocation.y - pads.top) / size.height : 0))
          } else {
            pinch?.magnification = value.magnification
          }
        }
        .onEnded { value in
          scrollOffset.pinchEnded = .now
          guard let zoom else { return }
          zoom.wrappedValue = min(max(zoom.wrappedValue * value.magnification, Self.zoomRange.lowerBound),
            Self.zoomRange.upperBound)
        }
    )
    .frame(maxHeight: .infinity)
  }

  private var hint: LocalizedStringKey {
    openedNode == nil ? "Tap a category to follow its money." : "Tap a subcategory for its share."
  }

  /// The explorer's zoom, with a pinch in progress applied.
  private var explorerScale: CGFloat {
    min(max((zoom?.wrappedValue ?? 1) * (pinch?.magnification ?? 1), Self.zoomRange.lowerBound),
      Self.zoomRange.upperBound)
  }

  /// Labels gain room as the explorer zooms, so a long name that is cut
  /// short at 1× reads in full once zoomed: up to 2.4 times as wide, and
  /// never wider than the chart's width leaves them.
  private func explorerLabelWidth(_ part: SankeyPart, width: CGFloat) -> CGFloat {
    var label = labelWidth * min(explorerScale, 2.4)
    while label > labelWidth, requiredWidth(part, labelWidth: label) > width { label -= 4 }
    return max(label, labelWidth)
  }

  /// What the explorer shows of the chart, inside its padding.
  private var viewport: CGSize {
    guard container != .zero else { return .zero }
    let pads = explorerPadding
    return CGSize(width: max(0, container.width - pads.leading - pads.trailing),
      height: max(0, container.height - pads.top - pads.bottom))
  }

  /// The explorer's room around the chart: the margin, and what the scroll
  /// view reaches under.
  private var explorerPadding: EdgeInsets {
    EdgeInsets(top: 0, leading: safeInsets.leading + SureTheme.margin, bottom: safeInsets.bottom,
      trailing: safeInsets.trailing + SureTheme.margin)
  }

  /// What is drawn now: an opened category, or the month, without
  /// subcategories when the card, or the explorer at its zoom, is too
  /// narrow for them.
  private var shownPart: SankeyPart {
    if let openedID, let part = SankeyPart.category(openedID, in: graph) { return part }
    let whole = SankeyPart(graph)
    let room = zoom == nil ? width : viewport.width * explorerScale
    guard room > 0, requiredWidth(whole) > room, let topLevel = SankeyPart.topLevel(of: graph) else {
      return whole
    }
    return topLevel
  }

  private func requiredWidth(_ part: SankeyPart, labelWidth: CGFloat? = nil) -> CGFloat {
    let shape = SankeyLayout.shape(of: part)
    return SankeyLayout.requiredWidth(columns: shape.columns, labelledMiddle: shape.labelledMiddle,
      labelWidth: labelWidth ?? self.labelWidth)
  }

  /// A band as a filled shape between two curves. A stroked curve this
  /// thick folds over itself where it turns steeply.
  private func ribbon(_ band: SankeyLayout.Band) -> Path {
    let half = max(0.5, band.thickness / 2)
    let middle = (band.source.x + band.target.x) / 2
    var path = Path()
    path.move(to: CGPoint(x: band.source.x, y: band.source.y - half))
    path.addCurve(to: CGPoint(x: band.target.x, y: band.target.y - half),
      control1: CGPoint(x: middle, y: band.source.y - half), control2: CGPoint(x: middle, y: band.target.y - half))
    path.addLine(to: CGPoint(x: band.target.x, y: band.target.y + half))
    path.addCurve(to: CGPoint(x: band.source.x, y: band.source.y + half),
      control1: CGPoint(x: middle, y: band.target.y + half), control2: CGPoint(x: middle, y: band.source.y + half))
    path.closeSubpath()
    return path
  }

  private func diagram(_ part: SankeyPart, size: CGSize, labelWidth: CGFloat? = nil) -> some View {
    let labelWidth = labelWidth ?? self.labelWidth
    let layout = SankeyLayout(part: part, size: size, labelWidth: labelWidth, labelHeight: labelHeight)
    let lastColumn = layout.columnCount - 1
    let selected = selectedID.flatMap { id in part.nodes.firstIndex { $0.id == id } }
    let lit: Set<Int>? = selected.map { index in
      Set(part.links.flatMap { $0.source == index || $0.target == index ? [$0.source, $0.target] : [] } + [index])
    }
    let placements: [Placement] = part.nodes.indices.map { index in
      let rank = layout.ranks[index]
      return rank == 0 && lastColumn > 0 ? .leading : rank == lastColumn ? .trailing : .inside
    }
    let labelFrames: [CGRect] = part.nodes.indices.map { index in
      let frame = layout.frames[index]
      let x = placements[index] == .leading ? frame.minX - labelWidth : frame.maxX
      return CGRect(x: x, y: layout.labelCenters[index] - labelHeight / 2, width: labelWidth, height: labelHeight)
    }
    return ZStack(alignment: .topLeading) {
      Canvas { context, _ in
        for band in layout.bands {
          let touches = selected.map { band.sourceIndex == $0 || band.targetIndex == $0 }
          let opacity: Double = touches == nil ? 0.28 : touches == true ? 0.5 : 0.07
          context.fill(ribbon(band), with: .linearGradient(
            Gradient(colors: [color(part.nodes[band.sourceIndex]).opacity(opacity),
              color(part.nodes[band.targetIndex]).opacity(opacity)]),
            startPoint: band.source, endPoint: band.target))
        }
        for (index, frame) in layout.frames.enumerated() {
          let dimmed = lit.map { !$0.contains(index) } ?? false
          context.fill(Path(roundedRect: frame.insetBy(dx: 0, dy: frame.height > 2 ? 0.5 : 0), cornerRadius: 2),
            with: .color(color(part.nodes[index]).opacity(dimmed ? 0.3 : 1)))
        }
      }
      .accessibilityHidden(true)
      ForEach(Array(part.nodes.enumerated()).filter { SankeyLayout.isLabelled($0.element) },
              id: \.element.id) { index, node in
        let placement = placements[index]
        label(for: node, placement: placement, isSelected: index == selected)
          .frame(width: labelWidth - 6, alignment: placement == .leading ? .trailing : .leading)
          .position(x: labelFrames[index].midX, y: labelFrames[index].midY)
          .opacity(lit.map { $0.contains(index) } ?? true ? 1 : 0.4)
          .accessibilityHidden(true)
      }
      // One button a node, over its bar and its label: what a finger and
      // VoiceOver both pick.
      ForEach(Array(part.nodes.enumerated()), id: \.element.id) { index, node in
        let bar = layout.frames[index].insetBy(dx: -12, dy: -4)
        let target = SankeyLayout.isLabelled(node) ? bar.union(labelFrames[index]) : bar
        Button { select(node.id) } label: { Color.clear.contentShape(.rect) }
          .buttonStyle(.plain)
          .frame(width: target.width, height: target.height)
          .position(x: target.midX, y: target.midY)
          .accessibilityLabel("\(node.name), \(Self.kindLabel(node.kind)), \(money(node.value))")
          .accessibilityAddTraits(index == selected ? .isSelected : [])
      }
    }
    .frame(width: size.width, height: size.height)
    .background {
      // A tap between the nodes lets go of the selection.
      Color.clear.contentShape(.rect).onTapGesture { select(nil) }
    }
  }

  private enum Placement { case leading, inside, trailing }

  private func label(for node: CashFlowGraph.Node, placement: Placement, isSelected: Bool) -> some View {
    VStack(alignment: placement == .leading ? .trailing : .leading, spacing: 0) {
      Text(node.name)
        .font(SureTheme.font(14, isSelected ? .bold : .semibold, relativeTo: .footnote))
        .foregroundStyle(SureTheme.text)
      Text(money(node.value))
        .font(SureTheme.font(13, relativeTo: .footnote))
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

  // MARK: The selected node

  private var selectedNode: CashFlowGraph.Node? {
    selectedID.flatMap { id in shownPart.nodes.first { $0.id == id } }
  }

  private var openedNode: CashFlowGraph.Node? {
    openedID.flatMap { id in graph.nodes.first { $0.id == id } }
  }

  private func detail(for node: CashFlowGraph.Node) -> some View {
    HStack(alignment: .center, spacing: 12) {
      Capsule()
        .fill(color(node))
        .frame(width: 4, height: 36)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        HStack(alignment: .firstTextBaseline) {
          Text(node.name)
            .font(SureTheme.bodyStrong)
            .foregroundStyle(SureTheme.text)
          Spacer(minLength: 8)
          Text(money(node.value))
            .font(SureTheme.bodyStrong)
            .foregroundStyle(SureTheme.text)
            .monospacedDigit()
            .amountPrivacy()
        }
        Text(share(of: node))
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
      }
      if openedID != node.id, SankeyPart.hasSubcategories(node.id, in: graph) {
        Button("Subcategories") { open(node.id) }
          .buttonStyle(PillButtonStyle())
          .accessibilityLabel("Show the subcategories of \(node.name)")
      }
    }
    .accessibilityElement(children: .contain)
  }

  /// Sure's percentage for the node, said against what Sure measured it by.
  private func share(of node: CashFlowGraph.Node) -> String {
    let percent = (node.percentage / 100).formatted(.percent.precision(.fractionLength(0...1)))
    if let parent = SankeyPart.parent(of: node.id, in: graph) {
      return String(localized: "\(percent) of \(parent.name)")
    }
    return switch node.kind {
    case .income: String(localized: "\(percent) of income")
    case .expense: String(localized: "\(percent) of spending")
    case .cashFlow: String(localized: "Everything that moved this month")
    case .surplus: String(localized: "Left over: \(percent) of the month’s cash flow")
    case .deficit: String(localized: "Overspent: \(percent) of the month’s cash flow")
    case .invested: String(localized: "Invested: \(percent) of the month’s cash flow")
    }
  }

  private func select(_ id: String?) {
    // A finger of a pinch lifting on a node is not a tap on it.
    guard pinch == nil, Date.now.timeIntervalSince(scrollOffset.pinchEnded) > 0.4 else { return }
    withAnimation(reduceMotion ? nil : .spring(duration: 0.3)) {
      selectedID = id == selectedID ? nil : id
    }
  }

  private func open(_ id: String?) {
    withAnimation(reduceMotion ? nil : .spring(duration: 0.35)) {
      openedID = id
      selectedID = id
    }
  }

  // MARK: Formatting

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

/// Where the explorer is scrolled to, and when a pinch last ended. A reference outside SwiftUI's state,
/// so scrolling does not redraw the chart.
private final class ScrollOffset {
  var point: CGPoint = .zero
  var pinchEnded: Date = .distantPast
}

private struct Pinch {
  var magnification: CGFloat
  /// Where the fingers came down, on the screen.
  var location: CGPoint
  /// The same place as a share of the chart's width and height.
  var share: CGPoint
}
