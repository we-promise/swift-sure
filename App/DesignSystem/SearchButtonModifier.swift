import SwiftUI

/// Search that waits behind a toolbar button. The button sits with the
/// screen's other actions, so the system places it with them: the top bar on
/// an iPhone, the side strip on an iPhone Duo. The system's own search button
/// stays in the top bar on a Duo, which is why this one is ours.
///
/// On a Mac search is the window's own search field.
struct SearchButtonModifier: ViewModifier {
  @Binding var text: String
  var prompt: LocalizedStringKey
  #if os(iOS)
  @State private var isSearching = false
  @FocusState private var isFocused: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  #endif

  func body(content: Content) -> some View {
    #if os(iOS)
    content
      .safeAreaInset(edge: .top, spacing: 0) {
        if isSearching {
          SearchField(text: $text, prompt: prompt, isFocused: $isFocused, cancel: stop)
            .transition(.opacity)
        }
      }
      .toolbar {
        ToolbarItem(placement: .primaryAction) {
          Button("Search", systemImage: "magnifyingglass", action: start)
        }
      }
    #else
    content.searchable(text: $text, prompt: prompt)
    #endif
  }

  #if os(iOS)
  private func start() {
    withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { isSearching = true }
    // Already open: the button brings the keyboard back.
    isFocused = true
  }

  private func stop() {
    isFocused = false
    text = ""
    withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { isSearching = false }
  }
  #endif
}

extension View {
  /// Adds search to the screen behind a toolbar button. See `SearchButtonModifier`.
  func searchButton(text: Binding<String>, prompt: LocalizedStringKey) -> some View {
    modifier(SearchButtonModifier(text: text, prompt: prompt))
  }
}
