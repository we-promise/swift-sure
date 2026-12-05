import SwiftUI

/// The frame every plain setup step shares: a way back, optional artwork, one
/// headline, one line under it, the step's own controls, and its buttons
/// pinned to the bottom. Plain night, so the moving sky stays for the moments.
enum SetupLeading {
  case back(() -> Void)
  case close(() -> Void)
  case none
}

struct SetupStepScaffold<Artwork: View, Content: View, Actions: View>: View {
  var title: LocalizedStringKey
  var detail: LocalizedStringKey?
  var leading: SetupLeading = .none
  @ViewBuilder var artwork: Artwork
  @ViewBuilder var content: Content
  @ViewBuilder var actions: Actions

  var body: some View {
    ScrollView {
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
            .foregroundStyle(.white.opacity(0.7))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 10)
        }
        content.padding(.top, 28)
      }
      .foregroundStyle(.white)
      .frame(maxWidth: 520, alignment: .leading)
      .padding(.horizontal, 24)
      .padding(.top, 76)
      .padding(.bottom, 16)
      .frame(maxWidth: .infinity)
    }
    .scrollBounceBehavior(.basedOnSize)
    .scrollDismissesKeyboard(.interactively)
    .safeAreaInset(edge: .bottom, spacing: 0) {
      VStack(spacing: 4) { actions }
        .frame(maxWidth: 520)
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity)
    }
    .overlay(alignment: .topLeading) { leadingButton }
    .background { SetupPlainBackground() }
    .environment(\.colorScheme, .dark)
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
    title: LocalizedStringKey, detail: LocalizedStringKey? = nil, leading: SetupLeading = .none,
    @ViewBuilder content: () -> Content, @ViewBuilder actions: () -> Actions
  ) {
    self.init(title: title, detail: detail, leading: leading, artwork: { EmptyView() }, content: content, actions: actions)
  }
}

/// Near black with one still breath of green in a corner.
struct SetupPlainBackground: View {
  var body: some View {
    ZStack {
      FirstRunPalette.night
      RadialGradient(
        colors: [FirstRunPalette.logoGreenDark.opacity(0.6), .clear],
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
        .foregroundStyle(.white)
        .frame(width: 44, height: 44)
        .background(.white.opacity(0.1), in: Circle())
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(label)
    .padding(.leading, 16)
    .padding(.top, 8)
  }
}
