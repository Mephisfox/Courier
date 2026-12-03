class_name BattleCatalogValidation
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][CatalogValidation][Rev: 1] Check the complete set of definitions reachable in one encounter
## @GenChain: [Loaded catalog] -> (check IDs, references, content contracts, policies and seats) -> [Entry validation]
## @GenUnit: Return: Empty string or the first invalid definition
## @Invariant: Authority: Catalog consistency | LegalPath: Validate loaded references against the same catalog | Never: Mutate authored resources


static func check(catalog: BattleCatalog) -> String:
	for definitions: Array in [catalog.units, catalog.skills, catalog.powers]:
		var ids := {}
		for definition: Resource in definitions:
			if definition == null or definition.id.is_empty() or ids.has(definition.id):
				return "本场战斗存在空定义或重复 ID"
			ids[definition.id] = true
	for definition: BattleSkill in catalog.skills:
		var config_error := definition.skill_type_error()
		if not config_error.is_empty():
			return "技能 %s (%s)：%s" % [definition.id, definition.skill_type, config_error]
		if definition.display_name.is_empty() or not _valid_skill(catalog, definition):
			return "技能 %s 的参数、目标或 Power 引用无效" % definition.id
	for definition: BattlePowerDefinition in catalog.powers:
		if not _valid_power(definition):
			return "Power %s 的归属、持续时间、次数、层数或数值定义无效" % definition.id
		var reaction_ids := {}
		for reaction in definition.reactions:
			if reaction == null or reaction.id.is_empty() or reaction_ids.has(reaction.id):
				return "Power %s 的响应为空或本地 ID 重复" % definition.id
			if reaction.scope == "expired_instance" and definition.duration_clock == "battle":
				return "Power %s / %s 的到期响应需要单位时钟" % [definition.id, reaction.id]
			reaction_ids[reaction.id] = true
			var error := Validate_PowerResponse.validation_error(reaction)
			if not error.is_empty():
				return "Power %s / %s：%s" % [definition.id, reaction.id, error]
			for spec in reaction.operations:
				if not catalog.contains_operation_reference(spec):
					return "Power %s / %s 的操作引用未装入本场" % [definition.id, reaction.id]
	for definition: BattleUnitDefinition in catalog.units:
		var occupied := {}
		for equipped in definition.skills:
			if equipped == null or catalog.skill(equipped.id) != equipped:
				return "单位 %s 装备了空或未装载的技能" % definition.id
			var slot := equipped.slot()
			if occupied.has(slot):
				return "单位 %s 的 %s 类别冲突：%s、%s" % [definition.id, slot, occupied[slot], equipped.id]
			occupied[slot] = equipped.id
		if definition.display_name.is_empty() or not _valid_unit(catalog, definition):
			return "单位 %s 的属性、技能或开局 Power 引用无效" % definition.id
	if catalog.encounter == null:
		return "缺少本场战斗的遭遇"
	if catalog.encounter.id.is_empty() or catalog.encounter.display_name.is_empty() or not _valid_encounter(catalog, catalog.encounter):
		return "遭遇 %s 的出场配置无效" % catalog.encounter.id
	return ""


static func _valid_power(definition: BattlePowerDefinition) -> bool:
	if definition.display_name.is_empty() or definition.max_layers < 1 or definition.initial_count < 0 or definition.max_count < definition.initial_count:
		return false
	if definition.ownership not in ["unit", "action"]:
		return false
	if definition.ownership == "action" and not Resolve_ActionPowers.accepts_lifetime(definition):
		return false
	if (definition.duration_clock not in ["battle", "cycle", "round", "turn_finish", "turn_prepare", "round_prepare"]
			or definition.use_scope not in ["none", "action", "damage"]):
		return false
	if definition.duration < 0 or (definition.duration_clock == "battle") != (definition.duration == 0):
		return false
	if definition.uses < 0 or (definition.use_scope == "none") != (definition.uses == 0):
		return false
	return Validate_PowerContribution.valid_tags(definition.tags) and Validate_PowerContribution.accepts(definition, definition.ownership)


static func _valid_skill(catalog: BattleCatalog, definition: BattleSkill) -> bool:
	if definition.target_rule not in BattleSkill.Target.values():
		return false
	if definition.effects.is_empty():
		return false
	for spec in definition.effects:
		if not Validate_SkillEffect.accepts(spec) or not catalog.contains_operation_reference(spec):
			return false
	return true


static func _valid_unit(catalog: BattleCatalog, definition: BattleUnitDefinition) -> bool:
	if definition.hp < 1 or definition.base_attack < 0 or definition.base_defense < 0 or definition.equipped_skill("skill_1") == null:
		return false
	if definition.max_energy < 1 or definition.energy_unit < 1 or definition.energy_unit > definition.max_energy:
		return false
	if not definition.enemy and definition.skills.size() != BattleSkill.SLOTS.size():
		return false
	if not _valid_enemy_policy(definition):
		return false
	var known_powers := {}
	for id in definition.starting_powers:
		var definition_power := catalog.power(id)
		if definition_power == null or definition_power.ownership != "unit" or known_powers.has(id):
			return false
		known_powers[id] = true
	return true


static func _valid_enemy_policy(definition: BattleUnitDefinition) -> bool:
	var policy := definition.enemy_policy
	if policy == null:
		return true
	if not definition.enemy or policy.regular_energy_budget < 0 or policy.skill_order.is_empty():
		return false
	var seen := {}
	for slot in policy.skill_order:
		var selected := definition.equipped_skill(slot)
		if selected == null or seen.has(slot) or selected.is_ultimate():
			return false
		seen[slot] = true
	return true


static func _valid_encounter(catalog: BattleCatalog, definition: BattleEncounter) -> bool:
	if definition.enemy_seats.is_empty() or definition.enemy_seats.size() > 3 \
			or definition.enemy_order.size() != definition.enemy_seats.size():
		return false
	var remaining := {}
	for seat in definition.enemy_seats:
		if seat == null or remaining.has(seat.id):
			return false
		var enemy := catalog.unit(seat.id)
		if enemy == null or not enemy.enemy:
			return false
		remaining[seat.id] = true
	for id in definition.enemy_order:
		if not remaining.erase(id):
			return false
	var setup := definition.setup
	if setup == null:
		return true
	for id in setup.hp_overrides:
		if not id is String or id.is_empty() or not setup.hp_overrides[id] is int or setup.hp_overrides[id] <= 0:
			return false
		if _is_enemy(catalog, id):
			return false
	return true


static func _is_enemy(catalog: BattleCatalog, id: String) -> bool:
	var definition := catalog.unit(id)
	return definition != null and definition.enemy
