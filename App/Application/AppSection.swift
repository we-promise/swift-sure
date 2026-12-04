/// The five tabs, in the order they sit in the tab bar.
enum AppSection: Int, CaseIterable, Hashable {
  case home
  case activity
  case plan
  case chat
  case more

  func moving(by offset: Int) -> AppSection {
    let destination = min(max(rawValue + offset, 0), Self.allCases.count - 1)
    return Self(rawValue: destination) ?? self
  }
}
