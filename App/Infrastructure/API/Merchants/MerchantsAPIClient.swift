import Foundation

struct MerchantsAPIClient {
  var transport: SureAPITransport

  /// Every merchant. The pinned contract returns them in one unpaginated
  /// array, and takes new ones only as a CSV upload, which this client does
  /// not use.
  func fetchAll() async throws -> [TransactionMerchant] {
    try await transport.send(APIRequest<[MerchantDetailDTO]>(
      method: .get,
      pathComponents: ["api", "v1", "merchants"]
    ))
    .map { TransactionMerchant(id: $0.id, name: $0.name, logoURL: MerchantLogoURL.parse($0.logoURL)) }
  }
}
