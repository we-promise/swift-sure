import Foundation
import Testing
@testable import Sure

@Suite("Rule wording")
struct RuleWordingTests {
  private static let transport = UUID(uuidString: "00000000-0000-4000-8000-000000000900")!
  private static let uber = UUID(uuidString: "00000000-0000-4000-8000-000000000901")!
  private static let unknown = UUID(uuidString: "00000000-0000-4000-8000-000000000999")!
  private let names = [Self.transport: "Transport", Self.uber: "Uber"]

  private func condition(
    _ kind: String, _ comparison: String, _ value: String?, _ subs: [TransactionRuleCondition] = []
  ) -> TransactionRuleCondition {
    TransactionRuleCondition(id: UUID(), kind: kind, comparison: comparison, value: value, subConditions: subs)
  }

  private func action(_ kind: String, _ value: String? = nil) -> TransactionRuleAction {
    TransactionRuleAction(id: UUID(), kind: kind, value: value)
  }

  private func rule(
    name: String? = nil, _ conditions: [TransactionRuleCondition], _ actions: [TransactionRuleAction]
  ) -> TransactionRule {
    TransactionRule(id: UUID(), name: name, isActive: true, effectiveDate: nil, conditions: conditions, actions: actions)
  }

  @Test("A rule reads as one sentence, with the category named instead of its ID")
  func sentence() {
    let rule = rule(
      [condition("transaction_name", "like", "Uber")],
      [action("set_transaction_category", Self.transport.uuidString.lowercased())]
    )
    #expect(RuleWording.sentence(rule, names: names) == "If the name contains “Uber”, set the category to Transport.")
    // An unnamed rule is called by what it does; a named one by its name.
    #expect(RuleWording.title(rule, names: names) == "If the name contains “Uber”, set the category to Transport.")
    var named = rule
    named.name = "Rides"
    #expect(RuleWording.title(named, names: names) == "Rides")
  }

  @Test("Several tests and actions are joined, and a group inside keeps its own joining word")
  func joined() {
    let rule = rule(
      [
        condition("transaction_amount", ">=", "100"),
        condition("compound", "or", nil, [
          condition("transaction_merchant", "=", Self.uber.uuidString),
          condition("transaction_notes", "is_null", nil)
        ]),
        condition("transaction_details", "like", "RIDE")
      ],
      [action("set_transaction_name", "Ride"), action("exclude_transaction"), action("auto_categorize")]
    )
    #expect(RuleWording.sentence(rule, names: names)
      == "If the amount is at least 100, (the merchant is Uber or the note is empty) and the bank’s description contains “RIDE”, "
      + "rename it to “Ride”, leave it out of reports and let Sure’s AI pick the category.")
  }

  @Test("A group that is the only test needs no brackets")
  func loneGroup() {
    let group = condition("compound", "and", nil, [
      condition("transaction_amount", "<", "5"), condition("transaction_amount", ">", "1")
    ])
    #expect(RuleWording.sentence(rule([group], [action("set_as_transfer_or_payment")]), names: names)
      == "If the amount is less than 5 and the amount is more than 1, mark it as a transfer or payment.")
    #expect(RuleWording.condition(condition("compound", "and", nil), names: names) == "an empty group")
  }

  @Test("No tests means every transaction; no actions means nothing is done")
  func empty() {
    #expect(RuleWording.sentence(rule([], [action("auto_detect_merchants")]), names: names)
      == "For every transaction, let Sure’s AI find the merchant.")
    #expect(RuleWording.sentence(rule([condition("transaction_name", "=", "Rent")], []), names: names)
      == "If the name is “Rent”, do nothing.")
  }

  @Test("A kind, comparison or joining word this build does not know is shown as Sure wrote it")
  func unknownKinds() {
    #expect(RuleWording.condition(condition("transaction_mood", "sounds_like", "grumpy"), names: names)
      == "transaction mood sounds like “grumpy”")
    #expect(RuleWording.action(action("send_to_the_moon", "42"), names: names) == "send to the moon 42")
    #expect(RuleWording.action(action("send_to_the_moon"), names: names) == "send to the moon")
    let group = condition("compound", "xor", nil, [
      condition("transaction_name", "=", "A"), condition("transaction_name", "=", "B")
    ])
    #expect(RuleWording.condition(group, names: names) == "the name is “A” xor the name is “B”")
  }

  @Test("An ID with no name is described, never shown raw")
  func unnamedIdentifiers() {
    let id = Self.unknown.uuidString.lowercased()
    #expect(RuleWording.action(action("set_transaction_category", id), names: names)
      == "set the category to a category this app can’t name")
    #expect(RuleWording.action(action("set_transaction_merchant", id), names: names)
      == "set the merchant to a merchant this app can’t name")
    #expect(RuleWording.action(action("set_transaction_tags", id), names: names) == "add the tag a tag this app can’t name")
    #expect(RuleWording.condition(condition("transaction_account", "=", id), names: names)
      == "the account is an account this app can’t name")
    #expect(RuleWording.action(action("send_to_the_moon", id), names: names) == "send to the moon something this app can’t name")
  }

  @Test("A known action without its value still reads; numbers are not quoted")
  func values() {
    #expect(RuleWording.action(action("set_transaction_category"), names: names) == "set the category")
    #expect(RuleWording.action(action("set_transaction_tags", " "), names: names) == "add a tag")
    #expect(RuleWording.action(action("set_investment_activity_label", "Dividend"), names: names)
      == "label the investment activity “Dividend”")
    #expect(RuleWording.condition(condition("transaction_amount", "<=", "-12.50"), names: names) == "the amount is at most -12.50")
    #expect(RuleWording.condition(condition("transaction_category", "=", Self.transport.uuidString), names: names)
      == "the category is Transport")
    #expect(RuleWording.condition(condition("transaction_type", "=", nil), names: names) == "the type is")
  }
}
