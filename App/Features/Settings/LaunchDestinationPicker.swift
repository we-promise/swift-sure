import SwiftUI

struct LaunchDestinationPicker: View {
  @AppStorage(LaunchDestination.storageKey) private var destination: LaunchDestination = .home

  var body: some View {
    Menu {
      Picker("Open on launch", selection: $destination) {
        ForEach(LaunchDestination.allCases, id: \.self) { option in
          Label(option.title, systemImage: option.symbol).tag(option)
        }
      }
      .pickerStyle(.inline)
    } label: {
      DestinationRow(
        title: "Open on launch", detail: destination.title,
        systemImage: "arrow.up.forward.app", isMenu: true
      )
    }
    .menuOrder(.fixed)
    .accessibilityLabel("Open on launch")
    .accessibilityValue(Text(destination.title))
    .accessibilityHint("Choose where Sure starts. Camera opens the receipt scanner.")
  }
}

private extension LaunchDestination {
  var title: LocalizedStringKey {
    switch self {
    case .home: "Home"
    case .camera: "Camera"
    case .activity: "Activity"
    case .plan: "Plan"
    case .chat: "Chat"
    case .more: "More"
    }
  }

  var symbol: String {
    switch self {
    case .home: "house"
    case .camera: "camera"
    case .activity: "list.bullet"
    case .plan: "calendar"
    case .chat: "bubble.left.and.bubble.right"
    case .more: "ellipsis"
    }
  }
}
