@tool
class_name BattleSkill
extends Resource
## @GenDomain: [10_Content][Combat][Definition][Rev: 18] Describe the skill type, target rule, casting costs and effects
## @GenChain: [Skill resource] -> (derive the slot and expose type-specific parameters) -> [Decision and skill use]
## @GenUnit: Return: Skill input and effect specifications
## @Invariant: Authority: Static skill configuration | LegalPath: Read through BattleCatalog | Never: Execute a battle mutation from the resource

const SLOTS := ["skill_1", "skill_2", "ultimate", "defend"]

enum Target { OPPONENT, ALLY, OTHER_ALLY, SELF }

var _bound_ops: Array[BattleOperationSpec] = []

@export_storage var effects: Array[BattleOperationSpec] = []:
	set(value):
		effects = value
		if Engine.is_editor_hint() or not _bound_ops.is_empty():
			_bound_ops = BattleOperationSpec.bind_list(self, _bound_ops, value)


@export_group("Identity")
@export var id := ""
@export_group("Presentation")
@export var display_name := ""
@export_group("Category")
@export_enum("skill_1", "skill_2", "ultimate", "defend") var skill_type := "skill_1":
	set(value):
		skill_type = "ultimate" if value == "ally_ultimate" else value
		if not uses_energy():
			energy_cost = 0
		if is_ultimate():
			immediate = false
		notify_property_list_changed()
@export_group("Casting")
@export var target_rule := Target.OPPONENT
@export var immediate := false
@export_group("Cost")
@export var energy_cost := 0
## Spend one whole instance held and applied by the caster. Required for ultimates.
@export var power_cost: BattlePowerDefinition
@export_group("Abilities")
@export var op_list: Array[BattleOperationSpec]:
	get:
		_bound_ops = BattleOperationSpec.bind_list(self, _bound_ops, effects)
		return effects
	set(value):
		_bound_ops = BattleOperationSpec.bind_list(self, _bound_ops, value, true)
		effects = value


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


func skill_type_error() -> String:
	if skill_type not in SLOTS:
		return "未知技能类型 " + skill_type
	if energy_cost < 0 or (not uses_energy() and energy_cost != 0):
		return "精力消耗与类别不符"
	if is_ultimate() and power_cost == null:
		return "大招必须配置单位 Power 费用（power_cost）"
	if power_cost != null and power_cost.mount_location != "unit":
		return "技能费用只能引用单位持有的 Power"
	if immediate and is_ultimate():
		return "大招不能配置即时出手"
	return ""


func _validate_property(property: Dictionary) -> void:
	match property.name:
		"op_list":
			property.usage &= ~PROPERTY_USAGE_STORAGE
			return
		"energy_cost":
			if uses_energy(): return
		"immediate":
			if not is_ultimate(): return
		_:
			return
	property.usage &= ~(PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_STORAGE)


func tooltip(actual_energy_cost: int = -1) -> String:
	var cost := energy_cost if actual_energy_cost < 0 else actual_energy_cost
	var costs := PackedStringArray()
	if cost > 0:
		costs.append("%d 精力" % cost)
	if power_cost != null:
		costs.append("消耗「%s」" % power_cost.display_name)
	if not costs.is_empty():
		return "%s · %s" % [display_name, " + ".join(costs)]
	for spec in effects:
		if spec.op == "change_energy" and spec.target == "action.actor":
			var amount: int = spec.operands()["amount"]
			if amount > 0:
				return "%s · 恢复 %d 精力" % [display_name, amount]
	return "%s · 零费" % display_name
