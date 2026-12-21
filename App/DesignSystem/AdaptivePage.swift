import SwiftUI

/// Measure the space the system leaves for this page, including when the
/// window is resized or the keyboard appears. Never split a nested detail.
struct AdaptivePage<Content: View>: View {
  @Environment(\.dynamicTypeSize) private var typeSize
  #if os(iOS)
  @Environment(\.verticalSizeClass) private var verticalSize
  #else
  private let verticalSize: UserInterfaceSizeClass? = nil
  #endif
  @ViewBuilder var content: (PageColumns) -> Content

  var body: some View {
    GeometryReader { geometry in
      let columns = PageColumns(
        width: geometry.size.width, typeSize: typeSize, compactHeight: verticalSize == .compact
      )
      content(columns)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .screenBackground()
  }
}

struct PageColumns {
  let width: CGFloat
  let typeSize: DynamicTypeSize
  let compactHeight: Bool

  var isSplit: Bool {
    #if os(iOS)
    !compactHeight && !typeSize.isAccessibilitySize && width >= (typeSize >= .xxLarge ? 760 : 600)
    #else
    false
    #endif
  }

  var pageWidth: CGFloat { isSplit ? min(width, 1_184) : min(max(width, 32), 672) }

  var sidebarWidth: CGFloat {
    min(376, max(270, pageWidth * 0.39))
  }

  var summaryWidth: CGFloat {
    let available = pageWidth - 2 * SureTheme.margin - SureTheme.gap
    return available * (width >= 760 ? 0.46 : 0.5)
  }

  /// Keep the same child views alive as the summary moves above the list.
  func sections<Summary: View, Rows: View>(
    @ViewBuilder summary: () -> Summary, @ViewBuilder rows: () -> Rows
  ) -> some View {
    let layout = isSplit
      ? AnyLayout(HStackLayout(alignment: .top, spacing: SureTheme.gap))
      : AnyLayout(VStackLayout(alignment: .leading, spacing: SureTheme.gap))
    return layout {
      VStack(alignment: .leading, spacing: SureTheme.gap, content: summary)
        .frame(width: isSplit ? summaryWidth : nil, alignment: .leading)
      VStack(alignment: .leading, spacing: SureTheme.gap, content: rows)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}
