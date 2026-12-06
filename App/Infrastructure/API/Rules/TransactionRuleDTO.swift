import Foundation

/// `Rule` in Sure's OpenAPI document.
struct TransactionRuleDTO: Decodable {
  var id: UUID
  var name: String?
  var resourceType: String
  var active: Bool
  var effectiveDate: LocalDate?
  var conditions: [ConditionDTO]
  var actions: [ActionDTO]

  struct ConditionDTO: Decodable {
    var id: UUID
    var conditionType: String
    var comparison: String
    var value: String?
    var subConditions: [ConditionDTO]

    enum CodingKeys: String, CodingKey {
      case id, value
      case conditionType = "condition_type"
      case comparison = "operator"
      case subConditions = "sub_conditions"
    }

    var condition: TransactionRuleCondition {
      TransactionRuleCondition(
        id: id, kind: conditionType, comparison: comparison, value: value,
        subConditions: subConditions.map(\.condition)
      )
    }
  }

  struct ActionDTO: Decodable {
    var id: UUID
    var actionType: String
    var value: String?

    enum CodingKeys: String, CodingKey {
      case id, value
      case actionType = "action_type"
    }
  }

  enum CodingKeys: String, CodingKey {
    case id, name, active, conditions, actions
    case resourceType = "resource_type"
    case effectiveDate = "effective_date"
  }

  /// The kinds of condition and action are passed through as written: a
  /// newer server may name one this build does not know, and the rule is
  /// still worth showing.
  var rule: TransactionRule {
    let name = name?.trimmingCharacters(in: .whitespacesAndNewlines)
    return TransactionRule(
      id: id,
      name: name?.isEmpty == false ? name : nil,
      isActive: active,
      effectiveDate: effectiveDate,
      conditions: conditions.map(\.condition),
      actions: actions.map { TransactionRuleAction(id: $0.id, kind: $0.actionType, value: $0.value) }
    )
  }
}

/// `RuleCollection`: one page of rules.
struct TransactionRuleCollectionDTO: Decodable {
  var data: [TransactionRuleDTO]
  var meta: RulePageMetaDTO
}

/// `RuleResponse`: one rule.
struct TransactionRuleResponseDTO: Decodable {
  var data: TransactionRuleDTO
}
