import CoreGraphics
import Foundation
import ImageIO

/// Inspect the bytes, not a provider's filename or reported type. Rasterize
/// one page at a time so that a PDF cannot open links in the receipt viewer.
struct ReceiptDocument {
  private let pdf: CGPDFDocument?
  private let image: CGImageSource?
  var pages: Int { pdf?.numberOfPages ?? 1 }
  var isPDF: Bool { pdf != nil }

  init(_ data: Data) throws {
    guard data.count <= Receipt.byteLimit else { throw ReceiptFailure.tooLarge }
    if data.starts(with: "%PDF-".utf8) {
      guard let provider = CGDataProvider(data: data as CFData), let document = CGPDFDocument(provider),
            document.isUnlocked, document.numberOfPages > 0
      else { throw ReceiptFailure.invalidDocument }
      guard document.numberOfPages <= Receipt.pageLimit else { throw ReceiptFailure.tooManyPages }
      pdf = document
      image = nil
    } else {
      pdf = nil
      guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            CGImageSourceGetCount(source) > 0 else { throw ReceiptFailure.invalidDocument }
      image = source
    }
    _ = try render(page: 0, pixels: 64)
  }

  func render(page: Int, pixels: Int) throws -> CGImage {
    if let pdf {
      guard let page = pdf.page(at: page + 1) else { throw ReceiptFailure.invalidDocument }
      let box = page.getBoxRect(.cropBox)
      let rotated = page.rotationAngle % 180 != 0
      let width = rotated ? box.height : box.width
      let height = rotated ? box.width : box.height
      guard width > 0, height > 0, width.isFinite, height.isFinite else { throw ReceiptFailure.invalidDocument }
      let longest = max(width, height)
      let w = max(1, Int(width / longest * CGFloat(pixels)))
      let h = max(1, Int(height / longest * CGFloat(pixels)))
      guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
      else { throw ReceiptFailure.invalidDocument }
      let bounds = CGRect(x: 0, y: 0, width: w, height: h)
      context.setFillColor(gray: 1, alpha: 1)
      context.fill(bounds)
      // Core Graphics centers small pages without enlarging them. Scale the
      // context first so a preview fills its bounds at every pixel density.
      let scale = min(bounds.width / width, bounds.height / height)
      guard scale.isFinite, scale > 0 else { throw ReceiptFailure.invalidDocument }
      context.scaleBy(x: scale, y: scale)
      let pageBounds = CGRect(x: 0, y: 0, width: width, height: height)
      context.concatenate(page.getDrawingTransform(.cropBox, rect: pageBounds, rotate: 0, preserveAspectRatio: true))
      context.drawPDFPage(page)
      guard let result = context.makeImage() else { throw ReceiptFailure.invalidDocument }
      return result
    }
    let options = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: pixels
    ] as CFDictionary
    guard let image, let result = CGImageSourceCreateThumbnailAtIndex(image, 0, options),
          CGImageSourceGetStatusAtIndex(image, 0) == .statusComplete else { throw ReceiptFailure.invalidDocument }
    return result
  }
}

struct ReceiptReader: ReceiptReading {
  func read(_ url: URL) async throws -> Data {
    let accessed = url.startAccessingSecurityScopedResource()
    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
    let file = try FileHandle(forReadingFrom: url)
    defer { try? file.close() }
    guard let data = try file.read(upToCount: Receipt.byteLimit + 1) else { throw ReceiptFailure.readFailed }
    guard data.count <= Receipt.byteLimit else { throw ReceiptFailure.tooLarge }
    return data
  }

  func preview(_ data: Data, page: Int, pixels: Int) async throws -> CGImage {
    try Task.checkCancellation()
    return try ReceiptDocument(data).render(page: page, pixels: pixels)
  }
}
