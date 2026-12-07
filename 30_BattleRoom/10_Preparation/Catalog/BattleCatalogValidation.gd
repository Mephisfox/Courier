class_name BattleCatalogValidation
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][CatalogValidation][Rev: 4] Validate reachable content and the combined character and equipment opening grants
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
		if definition.power_cost != null and catalog.power(definition.power_cost.id) != definition.power_cost:
			return "技能 %s 的费用 Power 未载入" % definition.id
		var config_error := definition.skill_type_error()
		if not config_error.is_empty():
			return "技能 %s (%s)：%s" % [definition.id, definition.skill_type, config_error]
		if definition.display_name.is_empty() or definition.effects.is_empty() or definition.target_rule not in BattleSkill.Target.values():
			return "技能 %s 的基础、目标或效果列表无效" % definition.id
		var error := _operations(catalog, definition, definition.effects)
		if not error.is_empty():
			return error
	for definition: BattlePowerDefinition in catalog.powers:
		if definition.layers_per_reapply < 1:
			return "Power %s 的 layers_per_reapply 必须至少为 1" % definition.id
		if not _valid_power(definition):
			return "Power %s 的挂载位置、期限、层数或类型标签无效" % definition.id
		var error := _operations(catalog, definition, definition.operations, definition)
		if not error.is_empty():
			return error
	for definition: BattleUnitDefinition in catalog.units:
		var occupied := {}
		for equipped in definition.skills:
			if equipped == null or catalog.skill(equipped.id) != equipped:
				return "单位 %s 装备了空或未装载的技能" % definition.id
			var slot := equipped.slot()
			if occupied.has(slot):
				return "单位 %s 的 %s 类别冲突：%s、%s" % [definition.id, slot, occupied[slot], equipped.id]
			occupied[slot] = equipped.id
		if not _valid_insertion(catalog, definition):
			return "单位 %s 的插入模式、入场 Power、充能上限、计数条件或固定技能无效" % definition.id
		if definition.display_name.is_empty() or not _valid_unit(catalog, definition):
			return "单位 %s 的属性、技能或开局 Power 引用无效" % definition.id
		var combination_error := Validate_Operation.starting_powers_error(catalog, definition)
		if not combination_error.is_empty():
			return combination_error
	if catalog.encounter == null:
		return "缺少本场战斗的遭遇"
	if catalog.encounter.id.is_empty() or catalog.encounter.display_name.is_empty() or not _valid_encounter(catalog, catalog.encounter):
		return "遭遇 %s 的出场配置无效" % catalog.encounter.id
	return ""


static func _operations(catalog: BattleCatalog, definition: Resource, entries: Array[BattleOperationSpec],
		power: BattlePowerDefinition = null) -> String:
	var source: String = definition.resource_path if not definition.resource_path.is_empty() else str(definition.get("id"))
	for index in entries.size():
		var spec := entries[index]
		var error := Validate_Operation.error(spec, power)
		if error.is_empty() and not catalog.contains_operation_reference(spec):
			error = "未装入引用资源"
		if not error.is_empty():
			return "%s [%s] 条目 %d (%s)：%s" % [source, definition.get("id"), index + 1, spec.op if spec != null else "-", error]
	var order_error := Validate_Operation.order_error(entries, power == null)
	return "" if order_error.is_empty() else "%s [%s]：%s" % [source, definition.get("id"), order_error]


static func _valid_power(definition: BattlePowerDefinition) -> bool:
	if definition.display_name.is_empty() or definition.initial_layers < 1 or definition.max_layers < definition.initial_layers:
		return false
	if definition.mount_location not in BattlePowerDefinition.MOUNT_LOCATIONS:
		return false
	if definition.duration_clock not in BattlePowerDefinition.DURATION_CLOCKS:
		return false
	if definition.mount_location == "action" and definition.has_duration_clock():
		return false
	if definition.duration < 0 or definition.has_duration_clock() != (definition.duration > 0):
		return false
	var known_types := {}
	for power_type in definition.power_type:
		if power_type.strip_edges().is_empty() or known_types.has(power_type):
			return false
		known_types[power_type] = true
	return true


static func _valid_unit(catalog: BattleCatalog, definition: BattleUnitDefinition) -> bool:
	if definition.hp < 1 or definition.base_attack < 0 or definition.base_defense < 0 or definition.equipped_skill("skill_1") == null:
		return false
	if definition.max_energy < 1 or definition.energy_unit < 1 or definition.energy_unit > definition.max_energy:
		return false
	if not definition.enemy and (definition.equipped_skill("skill_2") == null or definition.equipped_skill("defend") == null):
		return false
	if not _valid_enemy_policy(definition):
		return false
	for id in definition.starting_powers:
		var definition_power := catalog.power(id)
		if definition_power == null or definition_power.mount_location != "unit":
			return false
	return true


static func _valid_insertion(catalog: BattleCatalog, definition: BattleUnitDefinition) -> bool:
	var power := definition.inserted_turn_power
	if power != null and (definition.insertion_mode == "none" or power.mount_location != "unit" or catalog.power(power.id) != power):
		return false
	if definition.insertion_mode == "counter":
		return definition.max_charge == 0 and definition.counter_count > 0 \
				and definition.counter_type in ["own_regular_turn_finished", "own_health_lost"] \
				and definition.counter_skill != null and catalog.skill(definition.counter_skill.id) == definition.counter_skill
	if definition.counter_skill != null or definition.counter_count != 0 or not definition.counter_type.is_empty():
		return false
	return (definition.insertion_mode == "none" and definition.max_charge == 0) \
			or (definition.insertion_mode == "charge" and definition.max_charge > 0)


static func _valid_enemy_policy(definition: BattleUnitDefinition) -> bool:
	var policy := definition.enemy_policy
	if policy == null:
		return true
	if not definition.enemy or policy.regular_energy_budget < 0 or policy.skill_order.is_empty():
		return false
	var seen := {}
	for slot in policy.skill_order:
		var selected := definition.equipped_skill(slot)
		if selected == null or seen.has(slot):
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
