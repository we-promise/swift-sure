import SwiftUI
import VisionKit

struct ReceiptScanner: UIViewControllerRepresentable {
  var finish: (Result<Data, Error>?) -> Void

  static var isSupported: Bool { VNDocumentCameraViewController.isSupported }

  func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }

  func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
    let controller = VNDocumentCameraViewController()
    controller.delegate = context.coordinator
    return controller
  }

  func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

  final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
    let finish: (Result<Data, Error>?) -> Void

    init(finish: @escaping (Result<Data, Error>?) -> Void) {
      self.finish = finish
    }

    func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
      finish(nil)
    }

    func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
      finish(.failure(error))
    }

    func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
      guard scan.pageCount > 0 else { finish(nil); return }
      guard scan.pageCount <= Receipt.pageLimit else { finish(.failure(ReceiptFailure.tooManyPages)); return }
      Task {
        let result = await Self.pdf(scan)
        finish(.success(result))
      }
    }

    private nonisolated static func pdf(_ scan: VNDocumentCameraScan) async -> Data {
      let renderer = UIGraphicsPDFRenderer(bounds: .zero)
      return renderer.pdfData { context in
        for index in 0..<scan.pageCount {
          autoreleasepool {
            let image = scan.imageOfPage(at: index)
            let bounds = CGRect(origin: .zero, size: image.size)
            context.beginPage(withBounds: bounds, pageInfo: [:])
            image.draw(in: bounds)
          }
        }
      }
    }
  }
}
