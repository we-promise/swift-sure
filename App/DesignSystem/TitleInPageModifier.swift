import SwiftUI

/// The bar of a screen that names itself: no system title, and always there,
/// so the title sits at the same height on every tab whether or not the
/// screen has toolbar actions.
///
/// Where the title goes depends on the bar. On a narrow iPhone the screen's
/// actions are in the top bar, so the title joins them on that line. On a
/// wide screen (an iPhone Duo, an iPad, a Mac) the actions are elsewhere and
/// the title stays in the page, drawn by `PageTitle`.
struct TitleInPageModifier: ViewModifier {
  @Environment(\.horizontalSizeClass) private var sizeClass
  var title: Text?
  var color: Color

  func body(content: Content) -> some View {
    content
      .navigationTitle("")
      #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar(.visible, for: .navigationBar)
      .toolbar {
        if let title, PageTitle.isInBar(sizeClass) {
          // Words, not a control: no glass behind them.
          if #available(iOS 26.0, *) {
            ToolbarItem(placement: .topBarLeading) { barTitle(title) }
              .sharedBackgroundVisibility(.hidden)
          } else {
            ToolbarItem(placement: .topBarLeading) { barTitle(title) }
          }
        }
      }
      #endif
  }

  private func barTitle(_ title: Text) -> some View {
    title
      .font(SureTheme.title)
      .foregroundStyle(color)
      .fixedSize()
      .accessibilityAddTraits(.isHeader)
  }
}

/// A tab screen's title in the page. Draws nothing where the top bar carries
/// the title instead; pair it with `titleInPage(_:)` using the same words.
struct PageTitle: View {
  @Environment(\.horizontalSizeClass) private var sizeClass
  var title: Text
  var color: Color = SureTheme.text

  init(_ title: LocalizedStringKey, color: Color = SureTheme.text) {
    self.title = Text(title)
    self.color = color
  }

  init(verbatim title: String, color: Color = SureTheme.text) {
    self.title = Text(verbatim: title)
    self.color = color
  }

  var body: some View {
    if !Self.isInBar(sizeClass) {
      title
        .font(SureTheme.title)
        .foregroundStyle(color)
        .accessibilityAddTraits(.isHeader)
    }
  }

  /// True where the top bar holds the screen's actions: a narrow iPhone.
  static func isInBar(_ sizeClass: UserInterfaceSizeClass?) -> Bool {
    #if os(iOS)
    sizeClass == .compact
    #else
    false
    #endif
  }
}

extension View {
  /// For a pushed screen whose title is in the page.
  func titleInPage() -> some View {
    modifier(TitleInPageModifier(title: nil, color: SureTheme.text))
  }

  /// For a tab screen: the title joins the top bar's actions on a narrow
  /// iPhone. Draw `PageTitle` with the same words for everywhere else.
  func titleInPage(_ title: LocalizedStringKey, color: Color = SureTheme.text) -> some View {
    modifier(TitleInPageModifier(title: Text(title), color: color))
  }

  func titleInPage(verbatim title: String, color: Color = SureTheme.text) -> some View {
    modifier(TitleInPageModifier(title: Text(verbatim: title), color: color))
  }
}
