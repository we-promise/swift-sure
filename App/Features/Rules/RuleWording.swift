import Foundation

/// Puts a rule into plain words: "If the name contains “Uber”, set the
/// category to Transport."
///
/// Sure names kinds of condition and action with its own keys and its API
/// description does not list them, so the keys known here are a courtesy. One
/// this build has not seen is shown as the server wrote it, with underscores
/// as spaces, instead of being left out or failing the rule.
enum RuleWording {
  /// What to call a rule in a list: its name, or what it does.
  static func title(_ rule: TransactionRule, names: [UUID: String]) -> String {
    rule.name ?? sentence(rule, names: names)
  }

  static func sentence(_ rule: TransactionRule, names: [UUID: String]) -> String {
    let actions = rule.actions.isEmpty
      ? String(localized: "do nothing")
      : join(rule.actions.map { action($0, names: names) }, with: "and")
    guard !rule.conditions.isEmpty else {
      return String(localized: "For every transaction, \(actions).")
    }
    let tests = conditions(rule.conditions, joinedWith: "and", names: names)
    return String(localized: "If \(tests), \(actions).")
  }

  /// One test, or a group of them in brackets when it sits among others.
  static func condition(_ condition: TransactionRuleCondition, names: [UUID: String], nested: Bool = false) -> String {
    if condition.kind == "compound" || !condition.subConditions.isEmpty {
      guard !condition.subConditions.isEmpty else { return String(localized: "an empty group") }
      let inner = conditions(condition.subConditions, joinedWith: condition.comparison, names: names)
      return nested && condition.subConditions.count > 1 ? "(\(inner))" : inner
    }
    let subject = subjectWords(condition.kind)
    guard condition.comparison != "is_null" else { return String(localized: "\(subject) is empty") }
    let verb = verbWords(condition.comparison)
    guard let value = valueWords(condition.value, kind: condition.kind, names: names) else { return "\(subject) \(verb)" }
    return "\(subject) \(verb) \(value)"
  }

  static func action(_ action: TransactionRuleAction, names: [UUID: String]) -> String {
    let value = valueWords(action.value, kind: action.kind, names: names)
    switch action.kind {
    case "set_transaction_category":
      return value.map { String(localized: "set the category to \($0)") } ?? String(localized: "set the category")
    case "set_transaction_tags":
      return value.map { String(localized: "add the tag \($0)") } ?? String(localized: "add a tag")
    case "set_transaction_merchant":
      return value.map { String(localized: "set the merchant to \($0)") } ?? String(localized: "set the merchant")
    case "set_transaction_name":
      return value.map { String(localized: "rename it to \($0)") } ?? String(localized: "rename it")
    case "set_investment_activity_label":
      return value.map { String(localized: "label the investment activity \($0)") }
        ?? String(localized: "label the investment activity")
    case "exclude_transaction":
      return String(localized: "leave it out of reports")
    case "set_as_transfer_or_payment":
      return String(localized: "mark it as a transfer or payment")
    case "auto_categorize":
      return String(localized: "let Sure’s AI pick the category")
    case "auto_detect_merchants":
      return String(localized: "let Sure’s AI find the merchant")
    default:
      let words = spaced(action.kind)
      return value.map { "\(words) \($0)" } ?? words
    }
  }

  private static func conditions(
    _ list: [TransactionRuleCondition], joinedWith comparison: String, names: [UUID: String]
  ) -> String {
    join(list.map { condition($0, names: names, nested: list.count > 1) }, with: comparison)
  }

  /// "a", "a and b", "a, b and c". A joining word this build does not know is
  /// used as the server wrote it.
  private static func join(_ parts: [String], with comparison: String) -> String {
    let word = switch comparison.lowercased() {
    case "or": String(localized: "or")
    case "and": String(localized: "and")
    default: comparison
    }
    guard parts.count > 1, let last = parts.last else { return parts.first ?? "" }
    return "\(parts.dropLast().joined(separator: ", ")) \(word) \(last)"
  }

  private static func subjectWords(_ kind: String) -> String {
    switch kind {
    case "transaction_name": String(localized: "the name")
    case "transaction_amount": String(localized: "the amount")
    case "transaction_merchant": String(localized: "the merchant")
    case "transaction_category": String(localized: "the category")
    case "transaction_account": String(localized: "the account")
    case "transaction_type": String(localized: "the type")
    case "transaction_details": String(localized: "the bank’s description")
    case "transaction_notes": String(localized: "the note")
    default: spaced(kind)
    }
  }

  private static func verbWords(_ comparison: String) -> String {
    switch comparison {
    case "like": String(localized: "contains")
    case "=": String(localized: "is")
    case ">": String(localized: "is more than")
    case ">=": String(localized: "is at least")
    case "<": String(localized: "is less than")
    case "<=": String(localized: "is at most")
    default: spaced(comparison)
    }
  }

  /// A value as a person would say it. An identifier becomes the name it
  /// stands for; one this app cannot name is described, never shown raw.
  /// Text is quoted, and numbers are left as they are.
  private static func valueWords(_ raw: String?, kind: String, names: [UUID: String]) -> String? {
    guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
    if let id = UUID(uuidString: raw) {
      if let name = names[id] { return name }
      if kind.contains("category") { return String(localized: "a category this app can’t name") }
      if kind.contains("merchant") { return String(localized: "a merchant this app can’t name") }
      if kind.contains("tag") { return String(localized: "a tag this app can’t name") }
      if kind.contains("account") { return String(localized: "an account this app can’t name") }
      return String(localized: "something this app can’t name")
    }
    if Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX")) != nil,
       raw.allSatisfy({ $0.isNumber || $0 == "." || $0 == "-" }) {
      return raw
    }
    return "“\(raw)”"
  }

  private static func spaced(_ key: String) -> String {
    key.replacingOccurrences(of: "_", with: " ")
  }
}
