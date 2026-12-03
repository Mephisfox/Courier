@tool
class_name BattleSkill
extends Resource
## @GenDomain: [10_Content][Combat][Definition][Rev: 16] Describe the skill type, target rule, ultimate trigger, costs and effects
## @GenChain: [Skill resource] -> (derive the slot and expose type-specific parameters) -> [Decision and skill use]
## @GenUnit: Return: Skill input and effect specifications
## @Invariant: Authority: Static skill configuration | LegalPath: Read through BattleCatalog | Never: Execute a battle mutation from the resource

const SLOTS := ["skill_1", "skill_2", "ultimate", "defend"]

const COUNTERS := ["none", "own_regular_turn_finished", "own_health_lost"]

enum Target { OPPONENT, ALLY, OTHER_ALLY, SELF }

@export var id := ""
@export var display_name := ""
@export_enum("skill_1", "skill_2", "ultimate", "defend") var skill_type := "skill_1":
	set(value):
		skill_type = "ultimate" if value == "ally_ultimate" else value
		if not uses_energy():
			energy_cost = 0
		if not is_ultimate():
			counter_type = "none"
			charge_cost = 0
		if is_ultimate():
			immediate = false
		notify_property_list_changed()
@export var target_rule := Target.OPPONENT
@export var energy_cost := 0
@export_enum("none", "own_regular_turn_finished", "own_health_lost") var counter_type := "none":
	set(value):
		counter_type = value
		if value == "none":
			counter_count = 0
		else:
			charge_cost = 0
			counter_count = maxi(1, counter_count)
		notify_property_list_changed()
@export_range(1, 1024, 1, "or_greater") var counter_count := 0
@export var charge_cost := 0
@export var immediate := false
@export var effects: Array[BattleOperationSpec] = []:
	set(value):
		effects = value
		if Engine.is_editor_hint():
			for spec in effects:
				if spec != null:
					spec.inspector_owner = "skill"
					spec.notify_property_list_changed()


func _set(property: StringName, value: Variant) -> bool:
	# Read previously saved skills. ResourceSaver writes only the current field names.
	match property:
		&"category": skill_type = value
		&"target": target_rule = value
		_: return false
	return true


func uses_energy() -> bool:
	return skill_type in ["skill_1", "skill_2"]


func is_ultimate() -> bool:
	return skill_type == "ultimate"


func slot() -> String:
	return skill_type


func uses_counter() -> bool:
	return is_ultimate() and counter_type != "none"


func skill_type_error() -> String:
	if skill_type not in SLOTS:
		return "未知技能类型 " + skill_type
	if energy_cost < 0 or (not uses_energy() and energy_cost != 0):
		return "精力消耗与类别不符"
	if charge_cost < 0 or charge_cost > BattleResourceScale.MAX_CHARGE or ((not is_ultimate() or uses_counter()) and charge_cost != 0):
		return "充能消耗与类别不符"
	if counter_type not in COUNTERS or (counter_type != "none" and not is_ultimate()):
		return "计数类型与类别不符"
	if (uses_counter() and counter_count < 1) or (not uses_counter() and counter_count != 0):
		return "计数次数与触发方式不符"
	if immediate and is_ultimate():
		return "大招不能配置即时出手"
	return ""


func _validate_property(property: Dictionary) -> void:
	match property.name:
		"energy_cost":
			if uses_energy(): return
		"charge_cost":
			if is_ultimate() and not uses_counter(): return
		"counter_type":
			if is_ultimate(): return
		"counter_count":
			if uses_counter(): return
		"immediate":
			if not is_ultimate(): return
		_:
			return
	property.usage &= ~(PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_STORAGE)


func tooltip(actual_energy_cost: int = -1) -> String:
	if uses_counter():
		var condition := "自身常规回合完成" if counter_type == "own_regular_turn_finished" else "自身实际失血"
		return "%s · %s ×%d" % [display_name, condition, counter_count]
	var cost := energy_cost if actual_energy_cost < 0 else actual_energy_cost
	var prices := PackedStringArray()
	if cost > 0:
		prices.append("%d 精力" % cost)
	if charge_cost > 0:
		prices.append("%d 充能" % charge_cost)
	if not prices.is_empty():
		return "%s · %s" % [display_name, "、".join(prices)]
	for spec in effects:
		if spec.op == "change_energy" and spec.target == "action.actor":
			var amount: int = spec.operands()["amount"]
			if amount > 0:
				return "%s · 恢复 %d 精力" % [display_name, amount]
	return "%s · 零费" % display_name
