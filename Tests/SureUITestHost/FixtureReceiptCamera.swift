import SwiftUI

/// This surface belongs to the UI host only. The app uses VisionKit.
struct FixtureReceiptCamera: View {
  let library: FixtureReceipts
  let finish: ReceiptCamera.Finish
  @State private var number = 1
  @State private var capturing = false
  @Environment(\.hidesAmounts) private var hidden

  var body: some View {
    VStack(spacing: 22) {
      Text("Scan receipt")
        .font(SureTheme.section)
        .frame(maxWidth: .infinity, minHeight: 48)
        .overlay(alignment: .leading) {
          Button("Cancel") { finish(nil) }
            .font(SureTheme.body)
            .frame(minHeight: 44)
            .padding(.leading, 18)
        }
      ZStack {
        LinearGradient(colors: [.white.opacity(0.24), .white.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing)
        Image(uiImage: Self.paper(number))
          .resizable()
          .scaledToFit()
          .blur(radius: hidden ? 12 : 0)
          .shadow(color: .black.opacity(0.4), radius: 10, y: 5)
          .padding(9)
          .overlay(RoundedRectangle(cornerRadius: 6).stroke(.yellow, lineWidth: 2))
          .rotationEffect(.degrees(-3))
          .padding(32)
          .accessibilityLabel("Sample coffee receipt")
      }
      Text("Simulator · Sample receipt")
        .font(SureTheme.smallStrong)
        .foregroundStyle(.white.opacity(0.85))
      Button {
        capturing = true
        let image = Self.paper(number)
        let data = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: image.size)).pdfData { page in
          page.beginPage()
          image.draw(at: .zero)
        }
        Task {
          await library.recordScan(data)
          finish(.success(data))
        }
      } label: {
        Circle().fill(.white).padding(6)
          .overlay(Circle().strokeBorder(.white, lineWidth: 3))
          .frame(width: 78, height: 78)
      }
      .accessibilityLabel("Capture sample receipt")
      .disabled(capturing)
      .padding(.bottom, 20)
    }
    .foregroundStyle(.white)
    .background(Color.black.ignoresSafeArea())
    .preferredColorScheme(.dark)
    .task { number = await library.nextNumber }
  }

  private static func paper(_ number: Int) -> UIImage {
    UIGraphicsImageRenderer(size: CGSize(width: 270, height: 360)).image { context in
      UIColor.white.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 270, height: 360))
      func line(_ text: String, y: CGFloat, size: CGFloat = 15, bold: Bool = false) {
        let attributes: [NSAttributedString.Key: Any] = [
          .font: UIFont.monospacedSystemFont(ofSize: size, weight: bold ? .bold : .regular),
          .foregroundColor: UIColor.black
        ]
        let string = text as NSString
        let width = string.size(withAttributes: attributes).width
        string.draw(at: CGPoint(x: (270 - width) / 2, y: y), withAttributes: attributes)
      }
      line("BLUE BOTTLE", y: 28, size: 25, bold: true)
      line("C O F F E E", y: 61, size: 13)
      line("Feb 15, 2024      #\(1000 + number)", y: 106)
      line("------------------------", y: 134)
      line("1  Cappuccino      $6.50", y: 165)
      line("------------------------", y: 194)
      line("TOTAL          $6.50", y: 226, size: 18, bold: true)
      line("Paid by card", y: 268, size: 13)
      line("Thank you!", y: 310, bold: true)
    }
  }
}
