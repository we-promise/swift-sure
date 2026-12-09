import SwiftUI
import UIKit

/// All artwork is generated locally. The fixture cannot contact a server.
struct FixtureMerchantLogos: View {
  @State private var images = MerchantLogoImageCache()
  private let rows: [FinanceTransaction] = [
    ("Cafe logo", "success", TransactionDetail.Source.sure),
    ("Failed logo", "failure", .sure),
    ("No logo", "", .sure),
    ("Wallet purchase", "wallet-must-not-load", .wallet)
  ].enumerated().map { index, item in
    FinanceTransaction(
      id: UUID(uuidString: "00000000-0000-4000-8000-00000000000\(index + 1)")!,
      merchant: item.0, category: "Dining", symbol: "fork.knife",
      date: try! LocalDate(year: 2026, month: 12, day: 8),
      amount: Money(minorUnits: 650, currency: CurrencyCode("USD")!), kind: .expense,
      accountID: UUID(uuidString: "00000000-0000-4000-8000-000000000101")!,
      detail: TransactionDetail(source: item.2,
        merchantLogoURL: item.1.isEmpty ? nil : URL(string: "https://fixture.example/\(item.1)"))
    )
  }

  var body: some View {
    NavigationStack {
      VStack(spacing: 0) {
        ForEach(rows) { row in
          NavigationLink {
            TransactionDetailView(transaction: row, siblings: rows)
          } label: {
            TransactionRow(transaction: row)
          }
          .buttonStyle(.plain)
        }
      }
      .navigationTitle("Merchant logos")
    }
    .environment(\.merchantLogoImageCache, images)
    .environment(\.merchantLogoLoader, FixtureLogoLoader())
  }
}

private struct FixtureLogoLoader: MerchantLogoLoading {
  func data(for url: URL) async throws -> Data {
    guard url.lastPathComponent == "success" else { throw URLError(.cannotDecodeContentData) }
    return await MainActor.run {
      UIGraphicsImageRenderer(size: CGSize(width: 128, height: 128)).pngData { context in
        UIColor.systemGreen.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 128, height: 128))
        UIColor.white.setFill()
        context.cgContext.fillEllipse(in: CGRect(x: 32, y: 32, width: 64, height: 64))
      }
    }
  }
}
