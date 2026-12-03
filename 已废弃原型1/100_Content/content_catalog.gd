extends RefCounted
## @GenDomain: [100_Content][Roster][Catalog][Rev: 1] ContentCatalog validates and indexes the authored prototype data
## @GenChain: [Typed content resources] -> (index and check references) -> [Definitions and a battle content signature]
## @GenUnit: Return: Shared definitions or the first content error
## @Invariant: Authority: Static definition lookup | LegalPath: Validate once before opening the application | Never: Mutate the loaded definitions during play

const DATA := preload("res://100_Content/prototype.tres")
const UnitDef := preload("res://100_Content/unit_def.gd")
const SkillDef := preload("res://100_Content/skill_def.gd")
const RuleDefinition := preload("res://40_Battle/Rule/RuleDefinition.gd")
const RuleSchema := preload("res://40_Battle/30_Resolution/20_Interpreter/RuleSchema.gd")
const EncounterDef := preload("res://100_Content/encounter_def.gd")
const DrawPoolDef := preload("res://100_Content/draw_pool_def.gd")

static var _loaded := false
static var _error := ""
static var _signature := ""
static var _units := {}
static var _skills := {}
static var _rules := {}
static var _encounters := {}


static func validation_error() -> String:
	_load()
	return _error


static func battle_signature() -> String:
	_load()
	return _signature


static func unit(id: String) -> UnitDef:
	_load()
	return _units.get(id)


static func skill(id: String) -> SkillDef:
	_load()
	return _skills.get(id)


static func rule(id: String) -> RuleDefinition:
	_load()
	return _rules.get(id)


static func encounter(id: String) -> EncounterDef:
	_load()
	return _encounters.get(id)


static func draw_pool() -> DrawPoolDef:
	return DATA.draw_pool


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var groups := [DATA.units, DATA.skills, DATA.rules, DATA.encounters]
	var indexes := [_units, _skills, _rules, _encounters]
	var fingerprint := []
	for index in range(groups.size()):
		var resources := []
		for definition: Resource in groups[index]:
			if definition == null or definition.id.is_empty() or indexes[index].has(definition.id):
				_error = "内容分组 %d 存在空条目或重复 ID" % index
				return
			indexes[index][definition.id] = definition
			resources.append(_exported_values(definition))
		fingerprint.append(resources)
	_error = _validate()
	if _error.is_empty():
		var hash_context := HashingContext.new()
		hash_context.start(HashingContext.HASH_SHA256)
		hash_context.update(var_to_bytes(fingerprint))
		_signature = hash_context.finish().hex_encode()


static func _validate() -> String:
	for definition: SkillDef in DATA.skills:
		if definition.display_name.is_empty() or definition.operation not in SkillDef.Operation.values() or definition.target not in SkillDef.Target.values():
			return "技能 %s 的名称或操作无效" % definition.id
		if definition.energy_cost < 0 or definition.energy_cost > 40 or definition.charge_cost < 0 or definition.charge_cost > 100 or definition.energy_gain < 0:
			return "技能 %s 的资源参数无效" % definition.id
		if definition.hit_count < 1 or mini(definition.power_percent, mini(definition.pose_damage, mini(definition.flat_damage, definition.heal))) < 0:
			return "技能 %s 的命中参数无效" % definition.id
		var valid_targets := [
			[SkillDef.Target.OPPONENT],
			[SkillDef.Target.ALLY, SkillDef.Target.OTHER_ALLY, SkillDef.Target.SELF],
			[SkillDef.Target.OTHER_ALLY],
			[SkillDef.Target.SELF],
			[SkillDef.Target.ALL_OPPONENTS],
		]
		if definition.target not in valid_targets[definition.operation]:
			return "技能 %s 的目标与操作不匹配" % definition.id
		if definition.operation == SkillDef.Operation.BIND:
			if not _rules.has(definition.binding_rule):
				return "技能 %s 引用了无效的绑定规则 %s" % [definition.id, definition.binding_rule]
		elif not definition.binding_rule.is_empty():
			return "技能 %s 的操作不支持绑定规则" % definition.id
	for grant: RuleDefinition in DATA.rules:
		var error := RuleSchema.validation_error(grant, _skills)
		if not error.is_empty():
			return "规则 %s 无效：%s" % [grant.id, error]
	for definition: UnitDef in DATA.units:
		if definition.display_name.is_empty() or definition.hp < 1 or definition.power < 0 or not _skills.has(definition.skill_1):
			return "单位 %s 的面板或技能无效" % definition.id
		for id in [definition.skill_2, definition.defend, definition.ultimate]:
			if (not definition.enemy or not id.is_empty()) and not _skills.has(id):
				return "单位 %s 引用了无效技能 %s" % [definition.id, id]
		var fallback := false
		var slots := [definition.skill_1] if definition.enemy else [definition.skill_1, definition.skill_2, definition.defend]
		for id: String in slots:
			var candidate: SkillDef = _skills[id]
			if not candidate.immediate and candidate.energy_cost == 0 and candidate.charge_cost == 0 and candidate.target != SkillDef.Target.OTHER_ALLY:
				fallback = true
		if not fallback:
			return "单位 %s 缺少零费常规行动" % definition.id
		if not _unique_known(definition.grants, _rules):
			return "单位 %s 的规则引用无效" % definition.id
		for id: String in [definition.skill_1, definition.skill_2, definition.defend, definition.ultimate]:
			var skill_definition: SkillDef = _skills.get(id)
			if skill_definition != null and skill_definition.operation == SkillDef.Operation.BIND and skill_definition.binding_rule not in definition.grants:
				return "单位 %s 使用技能 %s 需要规则 %s" % [definition.id, id, skill_definition.binding_rule]
	for definition: EncounterDef in DATA.encounters:
		if definition.enemy_seats.size() != 3 or not _unique_known(definition.enemy_seats, _units) or not _unique_known(definition.enemy_order, _units) or definition.enemy_order.size() != definition.enemy_seats.size():
			return "遭遇 %s 的敌方站位或顺序无效" % definition.id
		for id in definition.enemy_order:
			if id not in definition.enemy_seats or not _units[id].enemy:
				return "遭遇 %s 引用了无效敌人 %s" % [definition.id, id]
		if not definition.timer_unit.is_empty() and (definition.timer_unit != definition.enemy_seats[1] or definition.timer_turns < 1 or _units[definition.timer_unit].ultimate.is_empty()):
			return "遭遇 %s 的首领计时无效" % definition.id
		if not definition.opening_skill.is_empty() and (definition.timer_unit.is_empty() or definition.opening_guard_hp < 1 or not _skills.has(definition.opening_skill) or not _units.has(definition.opening_focus_unit) or _units[definition.opening_focus_unit].enemy):
			return "遭遇 %s 的开场演示配置无效" % definition.id
		if not definition.opening_skill.is_empty() and _skills[definition.opening_skill].target != SkillDef.Target.OPPONENT:
			return "遭遇 %s 的演示技能需要指定一个对手" % definition.id
	if not _encounters.has("regular") or not _encounters.has("guard_demo"):
		return "缺少原型遭遇"
	var pool := DATA.draw_pool
	if pool == null or pool.cost < 1 or pool.free_currency < 1 or pool.starting_party.size() != 5 or not _unique_known(pool.members, _units) or not _unique_known(pool.starting_party, _units):
		return "抽卡池或初始编队无效"
	for id in pool.members:
		if _units[id].enemy:
			return "抽卡池包含敌人 %s" % id
	for id in pool.starting_party:
		if id not in pool.members:
			return "初始编队角色 %s 未加入抽卡池" % id
	return ""


static func _unique_known(ids: Array, definitions: Dictionary) -> bool:
	var seen := {}
	for id in ids:
		if seen.has(id) or not definitions.has(id):
			return false
		seen[id] = true
	return true


static func _exported_values(definition: Resource) -> Dictionary:
	var values := {}
	for property in definition.get_property_list():
		var usage: int = property["usage"]
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE and usage & PROPERTY_USAGE_STORAGE:
			values[property["name"]] = definition.get(property["name"])
	return values
