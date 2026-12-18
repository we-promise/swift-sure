import Foundation

extension JSONDecoder.DateDecodingStrategy {
  public static let sureTimestamp = JSONDecoder.DateDecodingStrategy.custom { decoder in
    let container = try decoder.singleValueContainer()
    let value = try container.decode(String.self)
    guard let date = SureTimestamp.parse(value) else {
      throw DecodingError.dataCorruptedError(
        in: container,
        debugDescription: "Expected an ISO 8601 date-time."
      )
    }
    return date
  }
}

private enum SureTimestamp {
  private static let whole = Date.ISO8601FormatStyle()
  private static let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

  private static let canonical = #/
    [0-9]{4}-[0-9]{2}-[0-9]{2}T
    (?:[01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]
    (\.[0-9]{3})?Z
    /#

  static func parse(_ value: String) -> Date? {
    // FormatStyle normalizes out-of-range times. Only use it for the two
    // canonical UTC forms that Sure sends, with a valid clock.
    if let match = value.wholeMatch(of: canonical) {
      if match.1 == nil { return try? whole.parse(value) }
      guard let date = try? fractional.parse(value) else { return nil }
      // Match ISO8601DateFormatter's conversion from Unix milliseconds.
      return Date(timeIntervalSince1970: (date.timeIntervalSince1970 * 1_000).rounded() / 1_000)
    }

    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.date(from: value) ?? ISO8601DateFormatter().date(from: value)
  }
}
