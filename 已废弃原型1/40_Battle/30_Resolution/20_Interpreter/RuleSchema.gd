extends RefCounted
## @GenDomain: [40_Battle][Combat][Schema][Rev: 1] RuleSchema defines the inputs and operations at each rule event
## @GenChain: [Authored entries] -> (check event, scope, conditions and operation arguments) -> [Validated rule definition]
## @GenUnit: Return: First invalid field or empty text
## @Invariant: Authority: Available event fields and operations | LegalPath: Validate definitions before evaluating any event | Never: Admit a write outside the event contract

const Definition := preload("res://40_Battle/Rule/RuleDefinition.gd")

const ACTION_FIELDS := ["source", "target", "skill", "action_kind"]
const HIT_FIELDS := ["source", "target", "original", "target_side", "index", "redirected", "skill"]
const FIELDS := {
	"action_started": ACTION_FIELDS,
	"action_finished": ACTION_FIELDS,
	"before_hit_recipient_lock": HIT_FIELDS,
	"hit_confirmed": HIT_FIELDS,
	"before_damage_apply": HIT_FIELDS + ["pending_damage"],
	"damage_applied": HIT_FIELDS + ["damage", "pose", "split"],
	"unit_defeated": ["source", "target", "target_side"],
	"unit_entered": ["source", "target", "original"],
}
const RESOURCE_ACTIONS := ["change_energy", "ensure_charge", "request_action"]
const OPERATIONS := {
	"action_started": RESOURCE_ACTIONS,
	"action_finished": RESOURCE_ACTIONS,
	"before_hit_recipient_lock": ["redirect_hit"],
	"hit_confirmed": ["set_damage_taken_percent"],
	"before_damage_apply": ["scale_damage", "split_damage", "change_count"],
	"damage_applied": RESOURCE_ACTIONS,
	"unit_defeated": ["change_count", "request_action"],
	"unit_entered": RESOURCE_ACTIONS + ["change_count"],
}
const STATE_REFS := ["rule.owner", "rule.owner_side", "rule.count", "rule.binding.target", "rule.binding.round", "battle.round"]
const UNIT_REFS := ["rule.owner", "rule.binding.target", "event.source", "event.target", "event.original"]


static func validation_error(rule: Definition, skills: Dictionary = {}) -> String:
	if rule.display_name.is_empty() or rule.max_count < 0 or rule.initial_count < 0 or rule.initial_count > rule.max_count or rule.entries.is_empty():
		return "规则 %s 的名称、计数范围或条目无效" % rule.id
	for index in range(rule.entries.size()):
		var error := _entry_error(rule.entries[index], skills)
		if not error.is_empty():
			return "规则 %s 条目 %d — %s" % [rule.id, index, error]
	return ""


static func _entry_error(entry: Dictionary, skills: Dictionary) -> String:
	var event: Variant = entry.get("event")
	if event not in FIELDS or entry.get("scope") not in ["field", "field_and_reserve", "target", "source"] or not entry.get("priority", 0) is int:
		return "时点、作用范围或优先级无效"
	var conditions: Variant = entry.get("conditions")
	var operations: Variant = entry.get("operations")
	if not conditions is Array or not operations is Array or operations.is_empty():
		return "条件与操作必须分别列出，且至少包含一个操作"
	for condition in conditions:
		if not condition is Dictionary or condition.get("compare") not in ["eq", "ne", "lt", "lte", "gt", "gte"]:
			return "无效条件"
		if not _valid_value(condition.get("left"), event) or not _valid_value(condition.get("right"), event):
			return "条件引用了该时点不提供的字段"
	for operation in operations:
		if not operation is Dictionary or operation.get("op") not in OPERATIONS[event]:
			return "操作在该时点不可用"
		if not _valid_operation(operation, event, skills):
			return "操作 %s 参数无效" % operation["op"]
	return ""


static func _valid_value(value: Variant, event: String) -> bool:
	if value is int or value is bool:
		return true
	if not value is String:
		return false
	if value.begins_with("event."):
		return value.trim_prefix("event.") in FIELDS[event]
	if value.begins_with("rule.") or value.begins_with("battle."):
		return value in STATE_REFS
	return true


static func _valid_operation(operation: Dictionary, event: String, skills: Dictionary) -> bool:
	var op: String = operation["op"]
	if op in ["redirect_hit", "split_damage", "change_energy", "ensure_charge", "set_damage_taken_percent", "request_action"]:
		var target: Variant = operation.get("target")
		if target not in UNIT_REFS or not _valid_value(target, event):
			return false
	match op:
		"scale_damage", "set_damage_taken_percent":
			return operation.get("percent") is int and operation["percent"] >= 0 and operation["percent"] <= 10000
		"split_damage":
			return operation.get("percent") is int and operation["percent"] > 0 and operation["percent"] <= 100
		"change_count":
			var records := {"before_damage_apply": "rule_applied", "unit_defeated": "rule_stacks", "unit_entered": "entry_charge"}
			return operation.get("amount") is int and operation.get("record", "") in ["", records[event]]
		"change_energy":
			return operation.get("amount") is int or operation.get("amount") in ["event.damage", "event.pose"] and event == "damage_applied"
		"ensure_charge":
			return operation.get("amount") is int and operation["amount"] >= 0 and operation["amount"] <= 100
		"request_action":
			var skill: Variant = operation.get("skill")
			return skill is String and not skill.is_empty() and (skills.is_empty() or skills.has(skill))
	return true
