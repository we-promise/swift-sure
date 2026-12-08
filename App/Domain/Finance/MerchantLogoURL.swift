import Foundation

/// Logo locations are untrusted, optional presentation data, validated again before any API authorization.
enum MerchantLogoURL {
  static func parse(_ value: String?) -> URL? {
    guard let value, !value.isEmpty,
          let components = URLComponents(string: value),
          components.scheme?.lowercased() == "https",
          let host = components.host, !host.isEmpty,
          components.user == nil, components.password == nil,
          components.fragment == nil else { return nil }
    return components.url
  }
}
