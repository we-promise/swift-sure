import Foundation

/// The merchants a Sure server knows. Sure takes new ones only as a CSV
/// file, so the app lists them and does not add any.
protocol MerchantsClient {
  func fetchMerchants() async throws -> [TransactionMerchant]
}
