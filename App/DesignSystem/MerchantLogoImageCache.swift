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
  private let decode: @Sendable (Data) async -> CGImage?

  init(decode: @escaping @Sendable (Data) async -> CGImage? = { data in
    await MerchantLogoImageDecoder().decode(data)
  }) {
    self.decode = decode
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
    let thumbnail = await decode(data)
    try Task.checkCancellation()
    guard generation == requestGeneration else { throw CancellationError() }
    guard let thumbnail else { return nil }
    let image = Image(decorative: thumbnail, scale: 1)
    images.setObject(Entry(image), forKey: url as NSURL, cost: thumbnail.bytesPerRow * thumbnail.height)
    return image
  }

  func reset() {
    generation += 1
    images.removeAllObjects()
  }
}

/// ImageIO parsing and eager decompression run on this actor, not the UI executor.
actor MerchantLogoImageDecoder {
  func decode(_ data: Data) -> CGImage? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 128,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true
          ] as CFDictionary) else { return nil }
    return thumbnail
  }
}
