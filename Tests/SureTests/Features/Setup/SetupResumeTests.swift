import Foundation
import Testing
@testable import Sure

struct SetupResumeTests {
  @Test func setupUnderWayIsRememberedUntilItEnds() throws {
    let name = "SetupResumeTests-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }

    #expect(SetupResume.path(in: defaults) == nil)
    SetupResume.remember(.server, in: defaults)
    #expect(SetupResume.path(in: defaults) == .server)
    SetupResume.remember(.demo, in: defaults)
    #expect(SetupResume.path(in: defaults) == .demo)
    SetupResume.remember(nil, in: defaults)
    #expect(SetupResume.path(in: defaults) == nil)
  }

  @Test func anUnknownStoredValueResumesNothing() throws {
    let name = "SetupResumeTests-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }

    defaults.set("somewhere else", forKey: SetupResume.storageKey)
    #expect(SetupResume.path(in: defaults) == nil)
  }
}
