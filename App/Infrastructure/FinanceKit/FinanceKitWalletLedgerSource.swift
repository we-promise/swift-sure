import Foundation

#if os(iOS) && FINANCEKIT_ENABLED
import FinanceKit

/// Reads every account Wallet shares with the app, one history token per
/// account, so an account shared later starts from its full history.
struct FinanceKitWalletLedgerSource: WalletLedgerSourcing {
  var store: FinanceStore = .shared

  func changes(since encodedCheckpoint: Data?) async throws -> WalletLedgerChanges {
    guard FinanceStore.isDataAvailable(.financialData),
          try await store.authorizationStatus() == .authorized else {
      throw WalletLedgerSourceError.unavailable
    }

    var checkpoint = try decodeCheckpoint(encodedCheckpoint)
    var upserted: [UUID: LocalLedgerTransaction] = [:]
    var deletedIDs: Set<UUID> = []

    for account in try await store.accounts(query: AccountQuery()) {
      let token = try decodeToken(checkpoint.transactionTokens[account.id])
      var newToken: FinanceStore.HistoryToken?
      do {
        let history = store.transactionHistory(forAccountID: account.id, since: token, isMonitoring: false)
        for try await change in history {
          // Later changes in the same read replace earlier ones.
          for transaction in change.inserted + change.updated {
            upserted[transaction.id] = try map(transaction)
            deletedIDs.remove(transaction.id)
          }
          for id in change.deleted {
            upserted[id] = nil
            deletedIDs.insert(id)
          }
          newToken = change.newToken
        }
      } catch let error as FinanceError where error == .historyTokenInvalid {
        throw WalletLedgerSourceError.checkpointInvalid
      }
      if let newToken {
        checkpoint.transactionTokens[account.id] = try JSONEncoder().encode(newToken)
      }
    }

    return WalletLedgerChanges(
      upserted: upserted.values.sorted { $0.id.uuidString < $1.id.uuidString },
      deletedIDs: deletedIDs.sorted { $0.uuidString < $1.uuidString },
      nextCheckpoint: try JSONEncoder().encode(checkpoint)
    )
  }

  private func decodeCheckpoint(_ data: Data?) throws -> Checkpoint {
    guard let data else { return Checkpoint(transactionTokens: [:]) }
    do { return try JSONDecoder().decode(Checkpoint.self, from: data) }
    catch { throw WalletLedgerSourceError.checkpointInvalid }
  }

  private func decodeToken(_ data: Data?) throws -> FinanceStore.HistoryToken? {
    guard let data else { return nil }
    do { return try JSONDecoder().decode(FinanceStore.HistoryToken.self, from: data) }
    catch { throw WalletLedgerSourceError.checkpointInvalid }
  }

  private func map(_ transaction: FinanceKit.Transaction) throws -> LocalLedgerTransaction {
    let isCredit: Bool
    switch transaction.creditDebitIndicator {
    case .credit: isCredit = true
    case .debit: isCredit = false
    @unknown default: throw WalletLedgerSourceError.unsupportedValue
    }
    // The mapper's credit direction yields the unsigned magnitude.
    let amount = try LocalFinancialBalanceMapper().map(
      amount: transaction.transactionAmount.amount,
      currencyCode: transaction.transactionAmount.currencyCode,
      direction: .credit
    )
    return LocalLedgerTransaction(
      id: transaction.id,
      accountID: transaction.accountID,
      amount: amount,
      isCredit: isCredit,
      transactionDescription: transaction.transactionDescription,
      merchantName: transaction.merchantName,
      type: LocalLedgerTransactionType(transaction.transactionType),
      status: LocalLedgerTransactionStatus(transaction.status),
      transactedAt: transaction.transactionDate,
      postedAt: transaction.postedDate
    )
  }

  private struct Checkpoint: Codable {
    var transactionTokens: [UUID: Data]
  }
}

extension LocalLedgerTransactionType {
  init(_ type: FinanceKit.TransactionType) {
    self = switch type {
    case .adjustment: .adjustment
    case .atm: .atm
    case .billPayment: .billPayment
    case .check: .check
    case .deposit: .deposit
    case .directDebit: .directDebit
    case .directDeposit: .directDeposit
    case .dividend: .dividend
    case .fee: .fee
    case .interest: .interest
    case .loan: .loan
    case .pointOfSale: .pointOfSale
    case .refund: .refund
    case .standingOrder: .standingOrder
    case .transfer: .transfer
    case .unknown: .unknown
    case .withdrawal: .withdrawal
    @unknown default: .unknown
    }
  }
}

extension LocalLedgerTransactionStatus {
  init(_ status: FinanceKit.TransactionStatus) {
    self = switch status {
    case .authorized: .authorized
    case .pending: .pending
    case .booked: .booked
    case .memo: .memo
    case .rejected: .rejected
    @unknown default: .unknown
    }
  }
}
#else
struct FinanceKitWalletLedgerSource: WalletLedgerSourcing {
  func changes(since checkpoint: Data?) async throws -> WalletLedgerChanges {
    throw WalletLedgerSourceError.unavailable
  }
}
#endif
