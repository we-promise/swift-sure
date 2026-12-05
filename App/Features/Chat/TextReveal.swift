/// Paces how a reply is typed onto the screen.
///
/// A reply arrives whole, so without this a long answer would pop in all at
/// once. Each step shows a little more: slowly when little is waiting, faster
/// when a lot is, so the screen catches up within a few seconds.
enum TextReveal {
  /// Steps per second.
  static let rate = 30.0

  /// How many characters to show after one more step.
  static func nextCount(current: Int, text: String) -> Int {
    let total = text.count
    guard current < total else { return total }
    let step = max(2, (total - current) / 25)
    var next = min(current + step, total)
    // Finish the word in progress, so words and Markdown marks are not shown
    // half-written.
    var index = text.index(text.startIndex, offsetBy: next)
    var extended = 0
    while index < text.endIndex, !text[index].isWhitespace, extended < 16 {
      index = text.index(after: index)
      next += 1
      extended += 1
    }
    return next
  }
}
