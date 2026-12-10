import Foundation

protocol MerchantLogoLoading: Sendable {
  func data(for url: URL) async throws -> Data
}
