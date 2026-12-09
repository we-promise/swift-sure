import SwiftUI

/// Decorative merchant artwork. Names remain in the adjacent accessible text.
struct MerchantLogoTile: View {
  let symbol: String
  let tint: Tint
  let url: URL?
  @Environment(\.merchantLogoLoader) private var loader
  @Environment(\.merchantLogoGeneration) private var generation
  @Environment(\.merchantLogoImageCache) private var cache
  @State private var loadedGeneration: Int?
  @State private var loadedURL: URL?
  @State private var image: Image?

  var body: some View {
    Group {
      if let image = displayedImage {
        image.resizable().scaledToFit()
          .frame(width: 40, height: 40)
          .clipShape(.rect(cornerRadius: SureTheme.tileRadius))
      } else {
        SureSymbol(symbol)
          .foregroundStyle(tint.ink)
          .frame(width: 40, height: 40)
          .background(tint.background, in: .rect(cornerRadius: SureTheme.tileRadius))
      }
    }
    .accessibilityHidden(true)
    .task(id: RequestIdentity(url: url, generation: generation)) {
      guard let url, let loader, let cache else { return }
      let requestGeneration = generation
      do {
        let decoded = try await cache.load(url, using: loader)
        try Task.checkCancellation()
        image = decoded
        loadedURL = url
        loadedGeneration = requestGeneration
      } catch {
        // Optional decoration: retain the category symbol, including after cancellation.
      }
    }
  }

  private struct RequestIdentity: Equatable {
    let url: URL?
    let generation: Int
  }

  private var displayedImage: Image? {
    guard let url else { return nil }
    if let cached = cache?.image(for: url) { return cached }
    return loadedURL == url && loadedGeneration == generation ? image : nil
  }
}

private struct MerchantLogoImageCacheKey: EnvironmentKey {
  static let defaultValue: MerchantLogoImageCache? = nil
}

private struct MerchantLogoLoaderKey: EnvironmentKey {
  static let defaultValue: (any MerchantLogoLoading)? = nil
}

private struct MerchantLogoGenerationKey: EnvironmentKey {
  static let defaultValue = 0
}

extension EnvironmentValues {
  var merchantLogoImageCache: MerchantLogoImageCache? {
    get { self[MerchantLogoImageCacheKey.self] }
    set { self[MerchantLogoImageCacheKey.self] = newValue }
  }

  var merchantLogoGeneration: Int {
    get { self[MerchantLogoGenerationKey.self] }
    set { self[MerchantLogoGenerationKey.self] = newValue }
  }

  var merchantLogoLoader: (any MerchantLogoLoading)? {
    get { self[MerchantLogoLoaderKey.self] }
    set { self[MerchantLogoLoaderKey.self] = newValue }
  }
}
