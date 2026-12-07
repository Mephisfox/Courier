@tool
extends RefCounted
## @GenDomain: [10_Content][Combat][Definition][Rev: 1] Name the supported comparisons in an authored Op
## @GenChain: [Inspector choice or stored comparison] -> (match the predicate and its required fields) -> [Same operands used by resolution]
## @GenUnit: Return: Playable condition, native parameter or precise admission error
## @Invariant: Authority: Authored predicates | LegalPath: Preserve the exact stored comparison | Never: Guess a replacement for an unknown condition

# A parameter, where present, replaces the right operand. Event requirements are
# derived from the two operands so the editor and Catalog check the same facts.
const RULES := {
	"hostile_caster": {"label": "本次施放者与持有者敌对", "left": "event.caster_side", "compare": "ne", "right": "power.holder_side"},
	"damage_from_applier": {"label": "本笔伤害来源是施加者", "left": "power.source", "compare": "eq", "right": "event.source"},
	"regular_turn": {"label": "本次是常规 Turn", "left": "event.turn_kind", "compare": "eq", "right": "regular"},
	"requested_unit": {"label": "本次请求目标为指定单位", "left": "event.requested_target", "compare": "eq", "right": "", "parameter": "Unit ID"},
	"holder_hp_below": {"label": "持有者生命百分比低于阈值", "left": "power.holder_hp_percent", "compare": "lt", "right": 50, "parameter": "HP Percent"},
	"skill_is": {"label": "本次使用指定技能", "left": "event.skill", "compare": "eq", "right": "", "parameter": "Skill ID"},
	"holder_side": {"label": "当前阵营是持有者所属阵营", "left": "event.side", "compare": "eq", "right": "power.holder_side"},
	"actor_is": {"label": "行动者为指定单位", "left": "event.actor", "compare": "eq", "right": "", "parameter": "Unit ID"},
}


static func choices(fields: Array) -> PackedStringArray:
	var ids := PackedStringArray()
	for id: String in RULES:
		if _missing_field(RULES[id], fields).is_empty():
			ids.append(id)
	return ids


static func label(id: String) -> String:
	return RULES[id].label


static func make(id: String) -> Dictionary:
	var rule: Dictionary = RULES[id]
	return {"left": rule.left, "compare": rule.compare, "right": rule.right}


static func parameters(id: String) -> Array[Dictionary]:
	var rule: Dictionary = RULES[id]
	var result: Array[Dictionary] = []
	if rule.has("parameter"):
		var numeric := rule.right is int
		result.append({"name": "right", "label": rule.parameter, "type": TYPE_INT if numeric else TYPE_STRING,
			"hint": PROPERTY_HINT_RANGE if numeric else PROPERTY_HINT_NONE, "hint_string": "0,100,1" if numeric else ""})
	return result


static func identify(row: Dictionary) -> String:
	if row.size() != 3 or not row.has_all(["left", "compare", "right"]):
		return ""
	if not row.left is String or not row.compare is String:
		return ""
	for id: String in RULES:
		var rule: Dictionary = RULES[id]
		if row.left != rule.left or row.compare != rule.compare:
			continue
		if rule.has("parameter") or (typeof(row.right) == typeof(rule.right) and row.right == rule.right):
			return id
	return ""


static func error(row: Dictionary, fields: Array) -> String:
	var id := identify(row)
	if id.is_empty():
		return "未知具名条件 %s" % str(row)
	var rule: Dictionary = RULES[id]
	var missing := _missing_field(rule, fields)
	if not missing.is_empty():
		return "%s 需要字段 %s" % [rule.label, missing]
	if not rule.has("parameter"):
		return ""
	if rule.right is int:
		if row.right is int and row.right >= 0 and row.right <= 100:
			return ""
	elif row.right is String and not row.right.strip_edges().is_empty():
		# The evaluator resolves namespaced strings at runtime. An ID parameter
		# must remain a literal, even when the resource was written by hand.
		if not row.right.contains(".") or row.right.get_slice(".", 0) not in ["event", "power", "battle", "action"]:
			return ""
	return "%s 的 %s 参数无效：%s" % [rule.label, rule.parameter, str(row.right)]


static func _missing_field(rule: Dictionary, fields: Array) -> String:
	for operand: Variant in [rule.left, rule.right]:
		if operand is String and operand.begins_with("event.") and operand.trim_prefix("event.") not in fields:
			return operand
	return ""
