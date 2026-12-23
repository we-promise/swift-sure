import SwiftUI

struct EditorDatePicker: View {
  @Binding var date: EditorDate
  var latest: Date?

  var body: some View {
    if let selection = Binding($date.selection) {
      Group {
        if let latest {
          DatePicker("Date", selection: selection, in: ...latest, displayedComponents: .date)
        } else {
          DatePicker("Date", selection: selection, displayedComponents: .date)
        }
      }
      .environment(\.timeZone, date.timeZone)
      .labelsHidden()
    } else {
      Text("This date is unavailable in your time zone.")
        .foregroundStyle(SureTheme.muted)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}
