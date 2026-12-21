#if os(iOS)
import SwiftUI
import Testing
@testable import Sure

@Suite struct PageColumnsTests {
  @Test func openDuoFitsBothOrientations() {
    for width: CGFloat in [669, 951] {
      let columns = PageColumns(width: width, typeSize: .large, compactHeight: false)
      #expect(columns.isSplit)
      #expect(columns.pageWidth == width)
      #expect(columns.sidebarWidth >= 270)
      #expect(columns.pageWidth - columns.sidebarWidth >= 360)
    }
  }

  @Test func foldedAndNarrowWindowsStack() {
    #expect(!PageColumns(width: 466, typeSize: .large, compactHeight: false).isSplit)
    #expect(!PageColumns(width: 678, typeSize: .large, compactHeight: true).isSplit)
    #expect(!PageColumns(width: 540, typeSize: .large, compactHeight: false).isSplit)
  }

  @Test func largerTextNeedsMoreSpace() {
    #expect(!PageColumns(width: 669, typeSize: .xxLarge, compactHeight: false).isSplit)
    #expect(PageColumns(width: 951, typeSize: .xxLarge, compactHeight: false).isSplit)
    #expect(!PageColumns(width: 951, typeSize: .accessibility1, compactHeight: false).isSplit)
  }
}
#endif
