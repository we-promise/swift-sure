import SwiftUI
import ImageIO

/// Decoded artwork lives only for the current connection, bounded by pixel cost.
@MainActor
final class MerchantLogoImageCache {
  private final class Entry {
    let image: Image
    init(_ image: Image) { self.image = image }
  }

  private let images = NSCache<NSURL, Entry>()
  private var generation = 0

  init() {
    images.totalCostLimit = 10 * 1_024 * 1_024
    images.countLimit = 256
  }

  func image(for url: URL) -> Image? {
    images.object(forKey: url as NSURL)?.image
  }

  func load(_ url: URL, using loader: any MerchantLogoLoading) async throws -> Image? {
    try Task.checkCancellation()
    if let image = image(for: url) { return image }
    let requestGeneration = generation
    let data = try await loader.data(for: url)
    try Task.checkCancellation()
    guard generation == requestGeneration else { throw CancellationError() }
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 128,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true
          ] as CFDictionary) else { return nil }
    let image = Image(decorative: thumbnail, scale: 1)
    images.setObject(Entry(image), forKey: url as NSURL, cost: thumbnail.bytesPerRow * thumbnail.height)
    return image
  }

  func reset() {
    generation += 1
    images.removeAllObjects()
  }
}
