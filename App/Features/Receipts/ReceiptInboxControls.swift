import SwiftUI

struct ReceiptInboxControls: View {
  @Binding var inbox: ReceiptInbox
  let count: Int
  let reviewCount: Int
  let dates: [Date]
  @Environment(\.calendar) private var calendar

  var body: some View {
    VStack(spacing: 0) {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 0) {
          ForEach(ReceiptInbox.Filter.allCases, id: \.self) { filter in
            Button { inbox.filter = filter } label: {
              let selected = inbox.filter == filter
              HStack(spacing: 4) {
                Text(filter.title)
                  .font(selected ? SureTheme.smallStrong : SureTheme.small)
                if filter == .review, reviewCount > 0 {
                  Text(reviewCount > 99 ? "99+" : String(reviewCount))
                    .font(SureTheme.font(12, .bold, relativeTo: .caption))
                    .foregroundStyle(SureTheme.onPrimary)
                    .monospacedDigit()
                    .padding(.horizontal, 5)
                    .frame(minWidth: 19, minHeight: 19)
                    .background(SureTheme.primary, in: .capsule)
                }
              }
              .fixedSize(horizontal: true, vertical: false)
              .padding(.horizontal, 7)
              .frame(maxWidth: .infinity, minHeight: 38)
              .background(selected ? SureTheme.surface : .clear, in: .capsule)
              .contentShape(.rect)
              .accessibilityElement(children: .ignore)
              .accessibilityLabel(label(filter))
            }
            .accessibilityAddTraits(inbox.filter == filter ? .isSelected : [])
            .accessibilityIdentifier("receipt-filter-\(filter)")
          }
        }
        .buttonStyle(.plain)
        .padding(3)
        .background(SureTheme.track.opacity(0.62), in: .capsule)

        Menu {
          Picker("Show receipts", selection: $inbox.filter) {
            ForEach(ReceiptInbox.Filter.allCases, id: \.self) { filter in
              Text(label(filter)).tag(filter)
            }
          }
        } label: {
          Label(label(inbox.filter), systemImage: "line.3.horizontal.decrease.circle")
            .font(SureTheme.bodyStrong)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
      }
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 12) {
          resultCount.fixedSize()
          Spacer(minLength: 0)
          sort.fixedSize()
          calendarMenu
        }
        HStack {
          sort
          Spacer(minLength: 0)
          calendarMenu
        }
      }
      .padding(.leading, 4)
      if let period = inbox.period {
        Button { inbox.period = nil } label: {
          let year = calendar.dateInterval(of: .year, for: period.start) == period
          Label(period.start.formatted(year ? .dateTime.year() : .dateTime.month(.wide).year()),
                systemImage: "xmark.circle.fill")
            .font(SureTheme.smallStrong)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(SureTheme.track.opacity(0.55), in: .capsule)
        }
        .accessibilityHint("Remove date filter")
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 10)
      }
    }
    .foregroundStyle(SureTheme.text)
    .padding(.top, 8)
  }

  private func label(_ filter: ReceiptInbox.Filter) -> String {
    if filter == .review, reviewCount > 0 { return String(localized: "Review, \(reviewCount)") }
    return filter.title
  }

  private var resultCount: some View {
    Text(count == 1 ? String(localized: "1 receipt") : String(localized: "\(count.formatted()) receipts"))
      .font(SureTheme.small)
      .monospacedDigit()
      .foregroundStyle(SureTheme.muted)
  }

  private var sort: some View {
    Menu {
      Picker("Sort by", selection: $inbox.order) {
        ForEach(ReceiptInbox.Order.allCases, id: \.self) { order in
          Text(order.title).tag(order)
        }
      }
    } label: {
      HStack(spacing: 5) {
        Text(inbox.order.title).font(SureTheme.smallStrong)
        Image(systemName: "chevron.down").font(SureTheme.glyphSmall)
      }
      .frame(minHeight: 48)
    }
    .accessibilityIdentifier("receipt-sort")
  }

  private var calendarMenu: some View {
    Menu {
      Button("All dates") { inbox.period = nil }
      let years = Dictionary(grouping: dates) { calendar.component(.year, from: $0) }
      ForEach(years.keys.sorted(by: >), id: \.self) { year in
        if let days = years[year], let first = days.first {
          Menu(String(year)) {
            Button(String(localized: "All of \(String(year))")) {
              inbox.period = calendar.dateInterval(of: .year, for: first)
            }
            let months = Set(days.compactMap { calendar.dateInterval(of: .month, for: $0)?.start })
            ForEach(months.sorted(by: >), id: \.self) { start in
              Button(start.formatted(.dateTime.month(.wide))) {
                inbox.period = calendar.dateInterval(of: .month, for: start)
              }
            }
          }
        }
      }
    } label: {
      Label("Filter by date saved", systemImage: "calendar")
        .labelStyle(.iconOnly)
        .font(SureTheme.glyph)
        .frame(width: 44, height: 44)
    }
  }
}
