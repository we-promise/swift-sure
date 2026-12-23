import SwiftUI
import SureKit

/// The same disclosure and unselected account list in Setup and Accounts.
struct WalletSharingChoices: View {
  let review: WalletSharingReview
  @Binding var selected: Set<UUID>

  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      VStack(alignment: .leading, spacing: 4) {
        Text("Send to").font(SureTheme.smallStrong).foregroundStyle(SureTheme.muted)
        Text(verbatim: review.serverURL.absoluteString)
          .font(SureTheme.bodyStrong)
          .fixedSize(horizontal: false, vertical: true)
      }
      .accessibilityElement(children: .combine)
      VStack(spacing: 0) {
        ForEach(review.accounts) { account in
          if account.id != review.accounts.first?.id { RowRule() }
          accountButton(account)
        }
      }
      .rowGroup()
      if review.accounts.count > FinanceKitUploadConsent.maximumAccounts {
        Text("Select up to 20 accounts.").font(SureTheme.small)
      }
      Text("Your Sure family can see the selected accounts, balances, transactions and merchants.")
      Text("Your server may send these details to providers it uses to enrich transactions.")
      Text("On iOS 26 or later, Sure requests hourly background updates, even when the app is closed. iOS decides when they run.")
      Text("Stop sharing in Accounts. Data already sent stays on the server.")
    }
    .font(SureTheme.body)
    .foregroundStyle(SureTheme.text)
    .fixedSize(horizontal: false, vertical: true)
  }

  private func accountButton(_ account: LocalFinancialAccount) -> some View {
    let isSelected = selected.contains(account.id)
    return Button {
      if isSelected { selected.remove(account.id) } else { selected.insert(account.id) }
    } label: {
      HStack(spacing: 12) {
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
          .font(SureTheme.section)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 3) {
          Text(verbatim: account.name).font(SureTheme.bodyStrong)
          Text(verbatim: account.institutionName).font(SureTheme.small).foregroundStyle(SureTheme.muted)
          if let balance = account.balance {
            Text(FinanceFormatters.currency(balance)).font(SureTheme.small)
              .monospacedDigit().amountPrivacy()
          } else {
            Text("Balance unavailable").font(SureTheme.small)
          }
        }
        Spacer(minLength: 0)
      }
      .multilineTextAlignment(.leading)
      .frame(minHeight: 48)
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .contentShape(.rect)
    }
    .buttonStyle(RowButtonStyle())
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .disabled(account.balance == nil || (!isSelected && selected.count >= FinanceKitUploadConsent.maximumAccounts))
  }
}
