import Foundation
import Observation

/// One security: what Sure knows of it and what it has cost lately.
@MainActor
@Observable
final class SecurityDetailStore {
  enum Prices: Equatable {
    case loading
    case loaded([SecurityPrice])
    case failed(String)
  }

  /// Nil until loaded, and when Sure could not say.
  private(set) var security: InvestmentSecurity?
  private(set) var prices: Prices = .loading

  private let client: any InvestmentsClient
  private let securityID: UUID
  private let calendar: Calendar
  private let now: () -> Date

  init(client: any InvestmentsClient, securityID: UUID, calendar: Calendar, now: @escaping () -> Date) {
    self.client = client
    self.securityID = securityID
    self.calendar = calendar
    self.now = now
  }

  func load() async {
    // The facts are a bonus: without them the holding still shows.
    if let loaded = try? await client.fetchSecurity(id: securityID) { security = loaded }
    do {
      guard let day = calendar.date(byAdding: .day, value: -InvestmentsStore.priceDays, to: now()),
            let start = try? LocalDate(day, in: calendar) else { throw DataFailure.unknown }
      let all = try await client.fetchSecurityPrices(securityID: securityID, from: start)
      prices = .loaded(Self.oneCurrency(all))
    } catch {
      let failure = DataFailure(error)
      if failure != .cancelled { prices = .failed(failure.localizedDescription) }
    }
  }

  /// A history is only a history in one currency: the one of the latest
  /// price. Prices in another are left out, never converted.
  static func oneCurrency(_ prices: [SecurityPrice]) -> [SecurityPrice] {
    guard let currency = prices.max(by: { $0.date < $1.date })?.currency else { return [] }
    return prices.filter { $0.currency == currency }
  }
}
