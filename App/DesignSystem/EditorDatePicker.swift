import SwiftUI

struct EditorDatePicker: View {
  @Binding var date: EditorDate
  var latest: Date?

  var body: some View {
    if let selection = Binding($date.selection) {
      ViewThatFits(in: .horizontal) {
        picker(selection).datePickerStyle(.compact)
        picker(selection).datePickerStyle(.wheel)
      }
      .environment(\.timeZone, date.timeZone)
      .labelsHidden()
    } else {
      Text("This date is unavailable in your time zone.")
        .foregroundStyle(SureTheme.muted)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  @ViewBuilder
  private func picker(_ selection: Binding<Date>) -> some View {
    if let latest {
      DatePicker("Date", selection: selection, in: ...latest, displayedComponents: .date)
    } else {
      DatePicker("Date", selection: selection, displayedComponents: .date)
    }
  }
}
