import Foundation

/// Reads Sure's transfer decisions. The pinned contract documents only reads
/// for these, so nothing here confirms, rejects or unmatches.
struct TransfersAPIClient {
  var transport: SureAPITransport

  /// Every pair Sure treats as a transfer, pending and confirmed.
  func fetchTransfers() async throws -> [MatchedTransfer] {
    try await everyPage(path: "transfers") { (page: TransferDecisionCollectionDTO) in
      try (page.transfers.map(Self.map), page.pagination)
    }
  }

  /// Every pair someone has said is not a transfer.
  func fetchRejectedTransfers() async throws -> [RejectedTransfer] {
    try await everyPage(path: "rejected_transfers") { (page: RejectedTransferCollectionDTO) -> ([RejectedTransfer], PaginationDTO) in
      let rejected = try page.rejectedTransfers.map {
        RejectedTransfer(
          id: $0.id, inflow: try Self.side($0.inflowTransaction), outflow: try Self.side($0.outflowTransaction)
        )
      }
      return (rejected, page.pagination)
    }
  }

  private func everyPage<Page: Decodable, Item>(
    path: String, items: (Page) throws -> ([Item], PaginationDTO)
  ) async throws -> [Item] {
    var page = 1
    var first: PaginationDTO?
    var all: [Item] = []
    while true {
      try Task.checkCancellation()
      let response = try await transport.send(APIRequest<Page>(
        method: .get,
        pathComponents: ["api", "v1", path],
        queryItems: [
          URLQueryItem(name: "page", value: String(page)),
          URLQueryItem(name: "per_page", value: "100")
        ]
      ))
      let (mapped, pagination) = try items(response)
      try pagination.validate(requestedPage: page, itemCount: mapped.count, first: first)
      first = first ?? pagination
      all += mapped
      guard page < pagination.totalPages else {
        guard all.count == pagination.totalCount else { throw SureAPIError.decoding }
        return all
      }
      page += 1
    }
  }

  private static func map(_ dto: TransferDecisionCollectionDTO.TransferDecisionDTO) throws -> MatchedTransfer {
    // A status this client does not know is not guessed at. A new kind of
    // transfer is still a transfer.
    guard let status = MatchedTransfer.Status(rawValue: dto.status),
          let currency = CurrencyCode(dto.currency), dto.amountCents >= 0 else {
      throw SureAPIError.decoding
    }
    let kind: MatchedTransfer.Kind = switch dto.transferType {
    case "liability_payment": .liabilityPayment
    case "loan_payment": .loanPayment
    default: .transfer
    }
    let notes = dto.notes?.trimmingCharacters(in: .whitespacesAndNewlines)
    return MatchedTransfer(
      id: dto.id, status: status, kind: kind, date: dto.date,
      amount: Money(minorUnits: dto.amountCents, currency: currency),
      notes: notes?.isEmpty == false ? notes : nil,
      inflow: try side(dto.inflowTransaction), outflow: try side(dto.outflowTransaction)
    )
  }

  private static func side(_ dto: TransferTransactionSideDTO) throws -> TransferSide {
    guard let currency = CurrencyCode(dto.currency), dto.amountCents != Int64.min else {
      throw SureAPIError.decoding
    }
    return TransferSide(
      transactionID: dto.id, name: dto.name, accountID: dto.account.id, accountName: dto.account.name,
      date: dto.date, signedAmount: Money(minorUnits: dto.amountCents, currency: currency)
    )
  }
}
