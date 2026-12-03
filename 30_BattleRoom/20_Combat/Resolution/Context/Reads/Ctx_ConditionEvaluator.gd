class_name Ctx_ConditionEvaluator
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Context][Rev: 9] Read published event fields and current battle or Power values for conditions
## @GenChain: [Condition operand or proposed event unit selector] -> (validate its namespace against declared fields and read actual values) -> [Bound comparison values or admission result]
## @GenUnit: Return: Current selector value
## @Invariant: Authority: Selector resolution | LegalPath: Read admitted paths against the current candidate | Never: Carry a cached value to another operation

const COMPARISONS := ["eq", "ne", "lt", "lte", "gt", "gte"]
const STATE_REFS := ["power.holder", "power.holder_side", "power.count", "power.source", "power.layers",
	"power.remaining_uses", "power.remaining_duration", "battle.round", "battle.cycle", "battle.turn_id",
	"power.holder_energy", "power.source_energy", "power.holder_hp", "power.holder_max_hp", "power.holder_hp_percent", "power.source_hp", "power.source_hp_percent"]
const UNIT_REFS := ["power.holder", "power.source", "event.source", "event.selected_target", "event.requested_target",
	"event.recipient", "event.defeated_unit", "event.entered_unit",
	"event.displaced_unit", "event.actor"]


static func condition(condition_spec: Dictionary, event: Dictionary, table: Dictionary,
		holder: String, power: Dictionary) -> Dictionary:
	var left: Variant = Ctx_ConditionEvaluator.read(condition_spec["left"], event, table, holder, power)
	var right: Variant = Ctx_ConditionEvaluator.read(condition_spec["right"], event, table, holder, power)
	var comparison: String = condition_spec["compare"]
	return {"left": condition_spec["left"], "right": condition_spec["right"], "compare": comparison,
		"left_value": left, "right_value": right, "passed": _compare(left, right, comparison)}


static func _compare(left: Variant, right: Variant, comparison: String) -> bool:
	match comparison:
		"eq": return left == right
		"ne": return left != right
	if not left is int or not right is int:
		return false
	match comparison:
		"gt": return left > right
		"gte": return left >= right
		"lt": return left < right
		"lte": return left <= right
	return false


static func read(value: Variant, event: Dictionary, table: Dictionary, holder: String,
		power: Dictionary = {}) -> Variant:
	if not value is String:
		return value
	if value.begins_with("event."):
		return event.get(value.trim_prefix("event."))
	match value:
		"battle.round": return table["round"]
		"battle.cycle": return BattleRoundState.cycle(table)
		"battle.turn_id": return BattleTurnState.turn_id(table)
		"power.holder": return holder
		"power.holder_side": return table["units"][holder]["side"]
		"power.holder_energy": return _unit(table, holder).get("energy")
		"power.source_energy": return _unit(table, power.get("source", "")).get("energy")
		"power.holder_hp": return _unit(table, holder).get("hp")
		"power.holder_max_hp": return _unit(table, holder).get("max_hp")
		"power.holder_hp_percent": return _hp_percent(_unit(table, holder))
		"power.source_hp": return _unit(table, power.get("source", "")).get("hp")
		"power.source_hp_percent": return _hp_percent(_unit(table, power.get("source", "")))
	if value.begins_with("power."):
		return power.get(value.trim_prefix("power."))
	return value


static func _unit(table: Dictionary, id: String) -> Dictionary:
	return table["units"].get(id, {})


static func _hp_percent(unit: Dictionary) -> Variant:
	if unit.is_empty():
		return null
	return floori(float(unit["hp"]) * 100.0 / float(unit["max_hp"]))


static func value_is_valid(value: Variant, fields: Array) -> bool:
	if value is int or value is bool:
		return true
	if not value is String:
		return false
	if value.begins_with("event."):
		return value.trim_prefix("event.") in fields
	if value.begins_with("battle.") or value.begins_with("power."):
		return value in STATE_REFS
	if value.begins_with("action."):
		return false
	return true


static func unit_is_valid(value: Variant, fields: Array) -> bool:
	return value in UNIT_REFS and value_is_valid(value, fields)
