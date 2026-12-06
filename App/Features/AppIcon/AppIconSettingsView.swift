#if os(iOS)
import SwiftUI

/// Picks the home-screen icon from a grid of the choices, the current one
/// ringed.
struct AppIconSettingsView: View {
  @State private var selected = AppIconSwitcher.current
  @State private var isChanging = false
  @State private var error: String?

  private let columns = [GridItem(.adaptive(minimum: 76, maximum: 96), spacing: 12)]

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        LazyVGrid(columns: columns, spacing: 20) {
          ForEach(AppIconChoice.allCases) { choice in
            tile(choice)
          }
        }
        .padding(SureTheme.cardPadding)
        .rowGroup()
        .padding(.top, 8)
        if let error {
          Text(error)
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.negative)
            .padding(.horizontal, 4)
        } else {
          Text("Every icon is Sure's own wordmark. The change shows on the home screen straight away.")
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
        }
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle("App icon")
    .navigationBarTitleDisplayMode(.inline)
    .sensoryFeedback(.selection, trigger: selected)
  }

  private func tile(_ choice: AppIconChoice) -> some View {
    let isOn = choice == selected
    return Button {
      Task { await pick(choice) }
    } label: {
      VStack(spacing: 8) {
        Image(choice.previewImageName)
          .resizable()
          .scaledToFit()
          .frame(width: 64, height: 64)
          .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
          .overlay {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
              .strokeBorder(SureTheme.rule, lineWidth: 1)
          }
          .padding(4)
          .overlay {
            RoundedRectangle(cornerRadius: 19, style: .continuous)
              .strokeBorder(isOn ? SureTheme.text : .clear, lineWidth: 2.5)
          }
        Text(choice.title)
          .font(isOn ? SureTheme.smallStrong : SureTheme.small)
          .foregroundStyle(isOn ? SureTheme.text : SureTheme.muted)
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .disabled(isChanging)
    .animation(.snappy(duration: 0.2), value: isOn)
    .accessibilityLabel(choice.title)
    .accessibilityAddTraits(isOn ? .isSelected : [])
  }

  private func pick(_ choice: AppIconChoice) async {
    guard choice != selected else { return }
    let previous = selected
    selected = choice
    error = nil
    isChanging = true
    defer { isChanging = false }
    do {
      try await AppIconSwitcher.set(choice)
    } catch {
      selected = previous
      self.error = "The icon was not changed. \(error.localizedDescription)"
    }
  }
}
#endif
