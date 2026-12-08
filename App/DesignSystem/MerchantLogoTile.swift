import SwiftUI
import ImageIO

/// Decorative merchant artwork. Names remain in the adjacent accessible text.
struct MerchantLogoTile: View {
  let name: String
  let tint: Tint
  let url: URL?
  @Environment(\.merchantLogoLoader) private var loader
  @Environment(\.merchantLogoGeneration) private var generation
  @State private var loadedGeneration: Int?
  @State private var loadedURL: URL?
  @State private var image: Image?

  var body: some View {
    Group {
      if loadedURL == url, loadedGeneration == generation, let image {
        image.resizable().scaledToFit()
          .frame(width: 40, height: 40)
          .clipShape(.rect(cornerRadius: SureTheme.tileRadius))
      } else {
        LetterTile(name: name, tint: tint)
      }
    }
    .accessibilityHidden(true)
    .task(id: RequestIdentity(url: url, generation: generation)) {
      image = nil
      loadedURL = nil
      loadedGeneration = nil
      guard let url, let loader else { return }
      do {
        let data = try await loader.data(for: url)
        try Task.checkCancellation()
        image = Self.decode(data)
        loadedURL = url
        loadedGeneration = generation
      } catch {
        // Optional decoration: retain the letter, including after cancellation.
      }
    }
  }

  private struct RequestIdentity: Equatable {
    let url: URL?
    let generation: Int
  }

  private static func decode(_ data: Data) -> Image? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 128,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true
          ] as CFDictionary) else { return nil }
    return Image(decorative: thumbnail, scale: 1)
  }
}

private struct MerchantLogoLoaderKey: EnvironmentKey {
  static let defaultValue: (any MerchantLogoLoading)? = nil
}

private struct MerchantLogoGenerationKey: EnvironmentKey {
  static let defaultValue = 0
}

extension EnvironmentValues {
  var merchantLogoGeneration: Int {
    get { self[MerchantLogoGenerationKey.self] }
    set { self[MerchantLogoGenerationKey.self] = newValue }
  }

  var merchantLogoLoader: (any MerchantLogoLoading)? {
    get { self[MerchantLogoLoaderKey.self] }
    set { self[MerchantLogoLoaderKey.self] = newValue }
  }
}
