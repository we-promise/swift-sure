import Foundation
import Testing
import SwiftUI
@testable import Sure

@Suite("Cash flow graph contract")
struct CashFlowGraphTests {
  @Test("Server graph survives offline cache encoding with its precision and currency")
  func roundTrip() throws {
    let summary = try summaryFixture()
    let graph = try #require(summary.sankey)
    #expect(graph.nodes.first { $0.id == "expense_shopping" }?.categoryColor == "#F79009")
    #expect(graph.spending.amount == Decimal(string: "32.345"))
    #expect(graph.income.currency.rawValue == "USD")
    let restored = try JSONDecoder().decode(CashFlowDTO.self, from: JSONEncoder().encode(CashFlowDTO(summary))).record()
    #expect(restored == summary)
  }

  @Test("Missing, null, and malformed category colors do not invalidate financial data")
  func categoryColors() throws {
    var dto = try JSONDecoder().decode(CashFlowDTO.self, from: APIFixture.data(named: "cash-flow-success"))
    for color in [nil, "not-a-color", "#F79009", "#6172F3"] as [String?] {
      dto.sankey?.graph?.nodes[2].color = color
      let graph = try #require(dto.record().sankey)
      #expect(graph.nodes[2].categoryColor == color)
      #expect((CashFlowChart.categoryColor(color) != nil) == (color?.hasPrefix("#") == true))
    }
  }

  @Test("Category hex colors remain distinct and invalid CSS safely falls back")
  func categoryColorRendering() {
    #expect(CashFlowChart.categoryColor("#F79009") == Color(.sRGB,
      red: 247.0 / 255, green: 144.0 / 255, blue: 9.0 / 255, opacity: 1))
    #expect(CashFlowChart.categoryColor("#F79009") != CashFlowChart.categoryColor("#6172F3"))
    #expect(CashFlowChart.categoryColor("#GGGGGG") == nil)
    #expect(CashFlowChart.categoryColor("var(--unknown)") == nil)
    #expect(CashFlowChart.categoryColor("var(--color-success)") == SureTheme.positive)
  }

  @Test("Graph amounts retain currencies with zero and three minor-unit digits", arguments: ["JPY", "BHD"])
  func currencies(code: String) throws {
    var dto = try JSONDecoder().decode(CashFlowDTO.self, from: APIFixture.data(named: "cash-flow-success"))
    dto.currency = code
    let graph = try #require(dto.record().sankey)
    #expect(graph.income.currency.rawValue == code)
    #expect(graph.spending.amount == Decimal(string: "32.345"))
  }

  @Test("Merged Sure graph preserves a spending-only deficit path")
  func spendingOnlyDeficit() throws {
    let dto = try JSONDecoder().decode(CashFlowGraphDTO.self,
      from: APIFixture.data(named: "cash-flow-sankey-deficit"))
    let graph = try dto.record(currency: #require(CurrencyCode("USD")))
    #expect(graph.income.amount == 0)
    #expect(graph.spending.amount == 160)
    #expect(graph.netSavings.amount == -160)
    #expect(graph.links.map { graph.nodes[$0.source].kind } == [.cashFlow, .deficit])
    #expect(graph.links.map { graph.nodes[$0.target].kind } == [.expense, .cashFlow])
    #expect(graph.links.allSatisfy { $0.value == 160 })
    let layout = SankeyLayout(graph: graph, size: CGSize(width: 420, height: 300))
    #expect(layout.columnCount == 3)
    #expect(layout.bands.count == 2)
    #expect(layout.bands.allSatisfy { $0.source.x < $0.target.x && $0.thickness > 0 })
  }

  @Test("Old cache records remain readable but do not invent a graph")
  func oldCache() throws {
    var summary = try summaryFixture(); summary.sankey = nil
    let restored = try JSONDecoder().decode(CashFlowDTO.self, from: JSONEncoder().encode(CashFlowDTO(summary))).record()
    #expect(restored.sankey == nil)
    #expect(restored.comparison == summary.comparison)
  }

  @Test("A graph that breaks its rules is left out and the month still loads", arguments: 0..<9)
  func malformed(caseIndex: Int) throws {
    var dto = try JSONDecoder().decode(CashFlowDTO.self, from: APIFixture.data(named: "cash-flow-success"))
    var graph = try #require(dto.sankey?.graph)
    switch caseIndex {
    case 0: graph.nodes[1].id = graph.nodes[0].id
    case 1: graph.links[0].target = 100
    case 2: graph.nodes[1].value = "NaN"
    case 3: graph.nodes[1].value = "-1"
    case 4: graph.links.append(.init(source: 0, target: 1, value: "1", percentage: "1"))
    case 5: graph.netSavings = "0"
    case 6: graph.nodes[2].kind = "account"
    case 7: graph.basis = "net_by_account"
    default: graph.links[0].value = "2000"
    }
    dto.sankey = CashFlowGraphField(graph)
    let summary = try dto.record()
    #expect(summary.sankey == nil)
    #expect(summary == (try { var expected = try summaryFixture(); expected.sankey = nil; return expected }()))
  }

  @Test("A graph whose net savings disagree with the month is left out")
  func disagreeingNetSavings() throws {
    var dto = try JSONDecoder().decode(CashFlowDTO.self, from: APIFixture.data(named: "cash-flow-success"))
    dto.netSavings = "967.6"
    #expect(try dto.record().sankey == nil)
  }

  @Test("A sankey object that is not a graph at all does not fail the month")
  func unreadableGraph() throws {
    var json = try #require(try JSONSerialization.jsonObject(
      with: APIFixture.data(named: "cash-flow-success")) as? [String: Any])
    json["sankey"] = ["basis": 4, "nodes": "none"]
    let dto = try JSONDecoder().decode(CashFlowDTO.self, from: JSONSerialization.data(withJSONObject: json))
    let summary = try dto.record()
    #expect(summary.sankey == nil)
    #expect(summary.income.amount == 1000)
  }

  @Test("Investing kept out of spending is its own outflow and survives the cache")
  func invested() throws {
    let dto = try JSONDecoder().decode(CashFlowGraphDTO.self,
      from: APIFixture.data(named: "cash-flow-sankey-invested"))
    let graph = try dto.record(currency: #require(CurrencyCode("USD")))
    #expect(graph.invested.amount == 500)
    #expect(graph.netSavings.amount == 1800)
    let invested = try #require(graph.nodes.first { $0.kind == .invested })
    #expect(invested.value == 500)
    #expect(invested.categoryColor == "#0d9488")
    let restored = try CashFlowGraphDTO(graph).record(currency: #require(CurrencyCode("USD")))
    #expect(restored == graph)
    let shape = SankeyLayout.shape(of: graph)
    #expect(shape.columns == 4)
    #expect(shape.rows == 4)
    #expect(shape.labelledMiddle)
    // Food, Invested and Surplus end in the last column beside Rent; Housing stays between.
    let layout = SankeyLayout(graph: graph, size: CGSize(width: 600, height: 300), labelWidth: 84, labelHeight: 34)
    #expect(layout.ranks == [1, 0, 2, 3, 3, 3, 3])
  }

  @Test("The Cash Flow node must carry spending plus investing when that is larger than income")
  func investedCapacity() throws {
    var dto = try JSONDecoder().decode(CashFlowGraphDTO.self,
      from: APIFixture.data(named: "cash-flow-sankey-invested"))
    dto.invested = "400.0"
    #expect(throws: (any Error).self) { try dto.record(currency: #require(CurrencyCode("USD"))) }
  }

  @Test("Layout stays within bounds and keeps band allocations within nodes")
  func layout() throws {
    let graph = try #require(summaryFixture().sankey)
    for size in [CGSize(width: 420, height: 300), CGSize(width: 1000, height: 500)] {
      let layout = SankeyLayout(graph: graph, size: size)
      #expect(layout.columnCount == 3)
      #expect(layout.ranks == [1, 0, 2, 2])
      for frame in layout.frames {
        #expect(frame.minX >= 0 && frame.minY >= 0)
        #expect(frame.maxX <= size.width && frame.maxY <= size.height)
      }
      for band in layout.bands {
        #expect(band.thickness > 0 && band.thickness.isFinite)
        #expect(band.source.x < band.target.x)
        let source = layout.frames[band.sourceIndex], target = layout.frames[band.targetIndex]
        #expect(band.source.y - band.thickness / 2 >= source.minY - 0.0001)
        #expect(band.source.y + band.thickness / 2 <= source.maxY + 0.0001)
        #expect(band.target.y + band.thickness / 2 <= target.maxY + 0.0001)
      }
    }
  }

  @Test("Labels in one column are spread apart and kept inside the chart")
  func labelSpread() {
    let spread = SankeyLayout.spread([50, 52, 51, 200], spacing: 30, within: 15...185)
    #expect(spread == [50, 110, 80, 185])
    let sorted = spread.sorted()
    #expect(zip(sorted, sorted.dropFirst()).allSatisfy { $1 - $0 >= 30 - 0.0001 })
    #expect(sorted.first! >= 15 && sorted.last! <= 185)
    // Order is kept: the first position stays above the third, the third above the second.
    #expect(spread[0] < spread[2] && spread[2] < spread[1])
  }

  @Test("Wide screens fit the chart; narrow ones scroll", arguments: [(3, false, 310.0, false),
    (4, true, 330.0, true), (4, true, 600.0, false), (5, true, 640.0, false), (5, true, 600.0, true)])
  func fitting(columns: Int, labelledMiddle: Bool, width: Double, scrolls: Bool) {
    let required = SankeyLayout.requiredWidth(columns: columns, labelledMiddle: labelledMiddle, labelWidth: 84)
    #expect((required > CGFloat(width)) == scrolls)
  }

  @Test("A narrow card drops subcategories and keeps every amount Sure sent")
  func topLevel() throws {
    let graph = try investedGraph()
    let top = try #require(SankeyPart.topLevel(of: graph))
    #expect(top.nodes.map(\.name) == ["Cash Flow", "Salary", "Housing", "Food", "Invested", "Surplus"])
    #expect(top.nodes.first { $0.name == "Housing" }?.value == 1000)
    #expect(top.links.count == 5)
    let shape = SankeyLayout.shape(of: top)
    #expect(shape.columns == 3 && !shape.labelledMiddle)
    #expect(SankeyLayout.requiredWidth(columns: shape.columns, labelWidth: 84) <= 310)
    #expect(SankeyPart.topLevel(of: try #require(summaryFixture().sankey)) == nil)
  }

  @Test("A category opens into its subcategories, and a subcategory knows its category")
  func openCategory() throws {
    let graph = try investedGraph()
    let housing = try #require(graph.nodes.first { $0.name == "Housing" })
    let rent = try #require(graph.nodes.first { $0.name == "Rent" })
    #expect(SankeyPart.hasSubcategories(housing.id, in: graph))
    #expect(!SankeyPart.hasSubcategories(rent.id, in: graph))
    #expect(!SankeyPart.hasSubcategories("cash_flow_node", in: graph))
    let part = try #require(SankeyPart.category(housing.id, in: graph))
    #expect(part.nodes.map(\.name) == ["Housing", "Rent"])
    #expect(part.links.map { [$0.source, $0.target] } == [[0, 1]])
    #expect(part.links.first?.value == 800)
    #expect(SankeyLayout(part: part, size: CGSize(width: 320, height: 220), labelWidth: 84).columnCount == 2)
    #expect(SankeyPart.parent(of: rent.id, in: graph)?.name == "Housing")
    #expect(SankeyPart.parent(of: housing.id, in: graph) == nil)
    #expect(SankeyPart.category(rent.id, in: graph) == nil)
    #expect(SankeyPart.category("missing", in: graph) == nil)
  }

  private func investedGraph() throws -> CashFlowGraph {
    try JSONDecoder().decode(CashFlowGraphDTO.self, from: APIFixture.data(named: "cash-flow-sankey-invested"))
      .record(currency: #require(CurrencyCode("USD")))
  }

  @Test("The plain three-column month has no middle labels, so it fits a phone")
  func threeColumns() throws {
    let graph = try #require(summaryFixture().sankey)
    let shape = SankeyLayout.shape(of: graph)
    #expect(shape.columns == 3 && !shape.labelledMiddle)
    #expect(SankeyLayout.isLabelled(graph.nodes[0]) == false)
  }

  @Test("Height grows with the fullest column and stays bounded")
  func height() {
    #expect(SankeyLayout.height(rows: 2, labelHeight: 34) == 220)
    #expect(SankeyLayout.height(rows: 10, labelHeight: 34) == 364)
    #expect(SankeyLayout.height(rows: 40, labelHeight: 34) == 640)
  }
}
