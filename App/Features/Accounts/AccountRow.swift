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
          subtitle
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

  private var showsInstitution: Bool { !row.institution.isEmpty && row.institution != row.name }

  /// The institution, and under it when its bank connection last synced.
  @ViewBuilder
  private var subtitle: some View {
    if showsInstitution {
      Text(row.institution)
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
        .lineLimit(1)
    }
    if let connection = row.connection {
      TimelineView(.periodic(from: .now, by: 60)) { timeline in
        Text(BankConnectionStatusText.short(for: connection, now: timeline.date))
          .font(SureTheme.small)
          .foregroundStyle(connection.needsAttention ? SureTheme.negative : SureTheme.muted)
          .lineLimit(1)
      }
    }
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
