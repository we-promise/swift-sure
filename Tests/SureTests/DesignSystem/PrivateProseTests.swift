import Testing
@testable import Sure

@Suite struct PrivateProseTests {
  @Test func keepsEachSpaceOnTheWordBeforeIt() {
    #expect(PrivateProse.words("You spent $1,240.50 on dining") == ["You ", "spent ", "$1,240.50 ", "on ", "dining"])
  }

  @Test func dropsRepeatedSpaces() {
    #expect(PrivateProse.words("Up  12%") == ["Up ", "12%"])
  }

  @Test func emptyTextHasNoWords() {
    #expect(PrivateProse.words("").isEmpty)
  }
}
