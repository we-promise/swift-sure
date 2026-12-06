import SwiftUI

/// One holding: what is held, what Sure knows of the security, and what the
/// security has cost lately.
struct HoldingDetailView: View {
  var holding: Holding
  @State private var detail: SecurityDetailStore

  init(store: InvestmentsStore, holding: Holding) {
    self.holding = holding
    _detail = State(initialValue: store.securityDetail(id: holding.securityID))
  }

  private var facts: [FigureFact] {
    var rows: [FigureFact] = [
      FigureFact("Shares", holding.quantity.shareCount),
      FigureFact("Price", holding.price, isAmount: true)
    ]
    if let cost = holding.averageCost { rows.append(FigureFact("Average cost", cost, isAmount: true)) }
    rows.append(FigureFact("Account", holding.accountName))
    rows.append(FigureFact("As of", FinanceFormatters.longDate(holding.date)))
    return rows
  }

  private var securityFacts: [FigureFact] {
    guard let security = detail.security else { return [] }
    var rows: [FigureFact] = [FigureFact("Ticker", security.ticker)]
    if security.kind == .cash { rows.append(FigureFact("Kind", String(localized: "Cash"))) }
    if let exchange = security.exchange { rows.append(FigureFact("Exchange", exchange)) }
    if let country = security.countryCode, !country.isEmpty {
      rows.append(FigureFact("Country", Locale.current.localizedString(forRegionCode: country) ?? country))
    }
    if let first = security.firstPriceOn { rows.append(FigureFact("Prices since", FinanceFormatters.fullDate(first))) }
    if security.isOffline { rows.append(FigureFact("Prices", String(localized: "No longer updated"))) }
    return rows
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        summary
        card(facts)
        SectionHeading("Price, last \(InvestmentsStore.priceDays) days")
        priceHistory
        if !securityFacts.isEmpty {
          SectionHeading("About")
          card(securityFacts)
        }
        if let url = detail.security?.websiteURL {
          Link(destination: url) {
            Label("Open its website", systemImage: "arrow.up.right")
          }
          .buttonStyle(SheetButtonStyle(fill: SureTheme.surface, ink: SureTheme.text))
        }
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle("Holding")
    #if os(iOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
    .task { await detail.load() }
  }

  private var summary: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(alignment: .top, spacing: 12) {
        LetterTile(name: holding.ticker, tint: Tint(name: holding.ticker))
        VStack(alignment: .leading, spacing: 2) {
          Text(holding.displayName)
            .font(SureTheme.bodyStrong)
            .foregroundStyle(SureTheme.text)
          Text(holding.ticker)
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
      }
      MoneyText(amount: holding.amount)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardSurface()
  }

  @ViewBuilder
  private var priceHistory: some View {
    switch detail.prices {
    case .loading:
      LoadingLines(count: 3, label: "Loading prices…")
        .cardSurface()
    case .failed(let message):
      Notice(message, retry: { await detail.load() })
    case .loaded(let prices):
      if let latest = prices.last {
        VStack(alignment: .leading, spacing: 16) {
          if prices.count > 1 { SecurityPriceChart(prices: prices) }
          VStack(spacing: 14) {
            ForEach(Array(prices.suffix(5).reversed().enumerated()), id: \.element.id) { index, price in
              if index > 0 { RowRule() }
              FigureRow(
                label: LocalizedStringKey(FinanceFormatters.fullDate(price.date)),
                value: price.isProvisional ? String(localized: "\(price.price), not final") : price.price
              )
            }
          }
        }
        .cardSurface()
        .accessibilityHint("Latest price \(latest.price)")
      } else {
        Text("Sure has no prices for it in this time.")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .frame(maxWidth: .infinity, alignment: .leading)
          .cardSurface()
      }
    }
  }

  private func card(_ rows: [FigureFact]) -> some View {
    VStack(spacing: 14) {
      ForEach(Array(rows.enumerated()), id: \.offset) { index, fact in
        if index > 0 { RowRule() }
        FigureRow(label: fact.label, value: fact.value, isAmount: fact.isAmount)
      }
    }
    .cardSurface()
  }
}
