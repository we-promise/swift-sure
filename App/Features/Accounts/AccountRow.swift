import SwiftUI

/// One account in a group: who holds it, its name, and its balance.
struct AccountRow: View {
  var row: AccountsListing.Row

  var body: some View {
    HStack(spacing: 12) {
      tile
      NameAmount {
        VStack(alignment: .leading, spacing: 2) {
          Text(row.name)
            .font(SureTheme.body)
            .foregroundStyle(SureTheme.text)
            .lineLimit(1)
          if !row.institution.isEmpty, row.institution != row.name {
            Text(row.institution)
              .font(SureTheme.small)
              .foregroundStyle(SureTheme.muted)
              .lineLimit(1)
          }
          if let connection = row.connection {
            // "Synced 2 hours ago" has to move on while the screen is up.
            TimelineView(.periodic(from: .now, by: 60)) { timeline in
              Text(BankConnectionStatusText.detail(for: connection, now: timeline.date))
                .font(SureTheme.small)
                .foregroundStyle(connection.needsAttention ? SureTheme.negative : SureTheme.muted)
                // A failed sync says when it last worked; that part must not be cut.
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            }
          }
        }
      } amount: {
        if let balance = row.balance {
          Text(FinanceFormatters.currency(balance))
            .font(SureTheme.bodyStrong)
            .monospacedDigit()
            // A zero balance steps back so the accounts with money stand out.
            .foregroundStyle(balance.amount == 0 ? SureTheme.muted : SureTheme.text)
        } else {
          Text("Balance unavailable")
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
        }
      }
      DisclosureChevron()
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(minHeight: 68)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder
  private var tile: some View {
    switch row.source {
    case .wallet:
      Image("AppleWallet")
        .resizable()
        .scaledToFit()
        .frame(width: 40, height: 40)
        .accessibilityLabel("Apple Wallet")
    case .sure:
      let owner = row.institution.isEmpty ? row.name : row.institution
      LetterTile(name: owner, tint: Tint(name: owner), round: true)
    }
  }
}
