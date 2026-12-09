import Foundation
import Testing
@testable import Sure

@Suite("Decoded merchant artwork")
@MainActor
struct MerchantLogoImageCacheTests {
  private let url = URL(string: "https://sure.example/api/v1/merchants/00000000-0000-4000-8000-000000000501/logo?v=one")!

  @Test("Rows reuse decoded artwork synchronously and checksum changes get fresh artwork")
  func reuse() async throws {
    let cache = MerchantLogoImageCache()
    let loader = LogoBytesLoader()
    #expect(try await cache.load(url, using: loader) != nil)
    #expect(cache.image(for: url) != nil)
    #expect(try await cache.load(url, using: loader) != nil)
    #expect(await loader.calls == 1)
    let changed = URL(string: url.absoluteString.replacingOccurrences(of: "v=one", with: "v=two"))!
    #expect(cache.image(for: changed) == nil)
    #expect(try await cache.load(changed, using: loader) != nil)
    #expect(await loader.calls == 2)
    cache.reset()
    #expect(cache.image(for: url) == nil)
    #expect(cache.image(for: changed) == nil)
    #expect(try await cache.load(url, using: loader) != nil)
    #expect(await loader.calls == 3)
  }

  @Test("A late response cannot repopulate the cache after reset")
  func staleResponse() async {
    let cache = MerchantLogoImageCache()
    await #expect(throws: CancellationError.self) {
      _ = try await cache.load(url, using: ResettingLogoLoader(cache: cache))
    }
    #expect(cache.image(for: url) == nil)
  }

  @Test("Reset during decoding cannot repopulate the cache")
  func resetDuringDecode() async {
    let connection = DecodingConnection()
    let cache = MerchantLogoImageCache { data in
      let thumbnail = await MerchantLogoImageDecoder().decode(data)
      await connection.cache?.reset()
      return thumbnail
    }
    connection.cache = cache
    await #expect(throws: CancellationError.self) {
      _ = try await cache.load(url, using: LogoBytesLoader())
    }
    #expect(cache.image(for: url) == nil)
  }

  @Test("Cancellation during decoding cannot populate the cache")
  func cancellationDuringDecode() async {
    let cache = MerchantLogoImageCache { data in
      let thumbnail = await MerchantLogoImageDecoder().decode(data)
      withUnsafeCurrentTask { $0?.cancel() }
      return thumbnail
    }
    let url = url
    let request = Task { try await cache.load(url, using: LogoBytesLoader()) }
    await #expect(throws: CancellationError.self) { _ = try await request.value }
    #expect(cache.image(for: url) == nil)
  }

  @Test("Invalid artwork is not cached")
  func invalidImage() async throws {
    let cache = MerchantLogoImageCache()
    #expect(try await cache.load(url, using: LogoBytesLoader(data: Data("not an image".utf8))) == nil)
    #expect(cache.image(for: url) == nil)
  }
}

actor LogoBytesLoader: MerchantLogoLoading {
  static let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/iZk9HQAAAABJRU5ErkJggg==")!
  var calls = 0
  let data: Data

  init(data: Data = LogoBytesLoader.png) { self.data = data }

  func data(for url: URL) async throws -> Data {
    calls += 1
    return data
  }
}

@MainActor
private struct ResettingLogoLoader: MerchantLogoLoading {
  let cache: MerchantLogoImageCache

  func data(for url: URL) async throws -> Data {
    cache.reset()
    return LogoBytesLoader.png
  }
}

@MainActor
private final class DecodingConnection {
  weak var cache: MerchantLogoImageCache?
}
