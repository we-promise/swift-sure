import SwiftUI

/// Every merchant Sure knows, with a tick on the current one and a field to
/// narrow a long list.
struct TransactionMerchantPicker: View {
  var store: TransactionEditingStore
  var currentID: UUID?
  /// True where the picker is a pushed page that goes back once one is picked.
  var goesBackOnPick = false
  var pick: (TransactionMerchant) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var filter = ""
  @State private var hasLoaded = false

  private var merchants: [TransactionMerchant] {
    let wanted = filter.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !wanted.isEmpty else { return store.merchants }
    return store.merchants.filter { $0.name.localizedCaseInsensitiveContains(wanted) }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: SureTheme.gap) {
      if store.merchants.isEmpty {
        if hasLoaded {
          Text("Sure has no merchants yet. It adds them as transactions come in from your banks.")
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
        } else {
          LoadingLines(count: 4, label: "Loading merchants…", style: .rows)
            .cardSurface()
        }
      } else {
        TextField("Find a merchant", text: $filter)
          .font(SureTheme.body)
          .textFieldStyle(.plain)
          .autocorrectionDisabled()
          .padding(.horizontal, 16)
          .frame(minHeight: 48)
          .background(SureTheme.surface, in: .capsule)
        if merchants.isEmpty {
          Text("No merchant matches that.")
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .padding(.horizontal, 4)
        } else {
          rows
        }
      }
    }
    .task {
      await store.loadMerchants()
      hasLoaded = true
    }
  }

  private var rows: some View {
    LazyVStack(spacing: 0) {
      ForEach(Array(merchants.enumerated()), id: \.element.id) { index, merchant in
        if index > 0 { RowRule(inset: .text) }
        let isCurrent = merchant.id == currentID
        Button {
          pick(merchant)
          if goesBackOnPick { dismiss() }
        } label: {
          HStack(spacing: 12) {
            Text(merchant.name)
              .font(SureTheme.body)
              .foregroundStyle(SureTheme.text)
              .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            if isCurrent {
              Image(systemName: "checkmark")
                .font(SureTheme.glyph)
                .foregroundStyle(SureTheme.text)
                .accessibilityHidden(true)
            }
          }
          .padding(.horizontal, 16)
          .frame(minHeight: 56)
          .contentShape(.rect)
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
      }
    }
    .rowGroup()
  }
}
