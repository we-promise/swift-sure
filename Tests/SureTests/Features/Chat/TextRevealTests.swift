import Testing
@testable import Sure

@Suite("Typing a reply onto the screen")
struct TextRevealTests {
  @Test("Shows everything, in whole words, and then stops")
  func revealsEverythingInWholeWords() {
    let text = "You spent **$46.31** on food last month, which is less than usual."
    var count = 0
    var steps = 0
    while count < text.count {
      let next = TextReveal.nextCount(current: count, text: text)
      #expect(next > count)
      // Each step ends at the end of the text or just before a space.
      if next < text.count {
        #expect(text[text.index(text.startIndex, offsetBy: next)].isWhitespace)
      }
      count = next
      steps += 1
    }
    #expect(count == text.count)
    #expect(steps > 3)
    #expect(TextReveal.nextCount(current: count, text: text) == text.count)
  }

  @Test("Speeds up when a lot is waiting")
  func speedsUp() {
    let long = String(repeating: "word ", count: 600)
    #expect(TextReveal.nextCount(current: 0, text: long) >= 100)
    #expect(TextReveal.nextCount(current: 0, text: "hi there you") <= 8)
  }
}
