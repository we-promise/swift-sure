import SwiftUI

/// The frame every plain setup step shares: a way back, optional artwork, one
/// headline, one line under it, the step's own controls, and its buttons
/// at the bottom. Plain ground, so the moving sky stays for the moments.
enum SetupLeading {
  case back(() -> Void)
  case close(() -> Void)
  case none
}

struct SetupStepScaffold<Artwork: View, Content: View, Actions: View>: View {
  @Environment(\.hasSetupBackground) private var hasSetupBackground
  var title: LocalizedStringKey
  var detail: LocalizedStringKey?
  var detailAccessibilityLabel: LocalizedStringKey? = nil
  var leading: SetupLeading = .none
  var centersForm = false
  @ViewBuilder var artwork: Artwork
  @ViewBuilder var content: Content
  @ViewBuilder var actions: Actions

  var body: some View {
    // The buttons are the last thing in the scroll, pushed to the bottom when
    // there is room. On a short screen or over the keyboard they follow the
    // content instead of floating over it.
    GeometryReader { proxy in
      ScrollView {
        VStack(spacing: 0) {
          if centersForm { Spacer(minLength: 0) }
          page
          Spacer(minLength: 24)
          VStack(spacing: 4) { actions }
            .frame(maxWidth: 520)
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, minHeight: proxy.size.height)
      }
      .scrollBounceBehavior(.basedOnSize)
      .scrollDismissesKeyboard(.interactively)
    }
    .overlay(alignment: .topLeading) { leadingButton }
    .background { if !hasSetupBackground { SetupPlainBackground() } }
  }

  private var page: some View {
    VStack(alignment: .leading, spacing: 0) {
      artwork
        .frame(maxWidth: .infinity)
        .padding(.bottom, 32)
      Text(title)
        .font(SureTheme.font(32, .medium, relativeTo: .largeTitle))
        .tracking(-0.7)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)
      if let detail {
        Text(detail)
          .font(SureTheme.body)
          .foregroundStyle(SetupPalette.ink.opacity(0.7))
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
          .accessibilityLabel(Text(detailAccessibilityLabel ?? detail))
          .padding(.top, 10)
      }
      content.padding(.top, 28)
    }
    .foregroundStyle(SetupPalette.ink)
    .frame(maxWidth: 520, alignment: .leading)
    .padding(.top, 76)
  }

  @ViewBuilder private var leadingButton: some View {
    switch leading {
    case .back(let action): SetupNavigationButton(symbol: "chevron.left", label: "Back", action: action)
    case .close(let action): SetupNavigationButton(symbol: "xmark", label: "Close", action: action)
    case .none: EmptyView()
    }
  }
}

extension SetupStepScaffold where Artwork == EmptyView {
  init(
    title: LocalizedStringKey, detail: LocalizedStringKey? = nil,
    detailAccessibilityLabel: LocalizedStringKey? = nil,
    leading: SetupLeading = .none, centersForm: Bool = false,
    @ViewBuilder content: () -> Content, @ViewBuilder actions: () -> Actions
  ) {
    self.init(
      title: title, detail: detail, detailAccessibilityLabel: detailAccessibilityLabel,
      leading: leading, centersForm: centersForm, artwork: { EmptyView() }, content: content, actions: actions
    )
  }
}

extension EnvironmentValues {
  @Entry var hasSetupBackground = false
}

/// The ground with one still breath of green in a corner.
struct SetupPlainBackground: View {
  var body: some View {
    ZStack {
      SetupPalette.ground
      RadialGradient(
        colors: [SetupPalette.glow.opacity(0.6), .clear],
        center: UnitPoint(x: 1, y: 0), startRadius: 0, endRadius: 380
      )
    }
    .ignoresSafeArea()
    .accessibilityHidden(true)
  }
}

struct SetupNavigationButton: View {
  var symbol: String
  var label: LocalizedStringKey
  var action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.body.weight(.semibold))
        .foregroundStyle(SetupPalette.ink)
        .frame(width: 44, height: 44)
        .background(SetupPalette.ink.opacity(0.1), in: Circle())
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(label)
    .padding(.leading, 16)
    .padding(.top, 8)
  }
}
