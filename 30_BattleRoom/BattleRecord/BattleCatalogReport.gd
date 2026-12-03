class_name BattleCatalogReport
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][CatalogReport][Rev: 3] Describe the loaded skill types, target rules and Power configuration for observers and replay exports
## @GenChain: [Loaded catalog] -> (report equipped effects, costs, automatic triggers and references) -> [Replay configuration]
## @GenUnit: Return: Detached diagnostic fields
## @Invariant: Authority: Configuration report format | LegalPath: Inspect loaded definitions | Never: Change a combat definition


static func describe(catalog: BattleCatalog) -> Dictionary:
	var starters := {}
	var unit_refs := {}
	var skill_refs := {}
	var power_refs := {}
	for definition in catalog.units:
		starters[definition.id] = definition.starting_powers.duplicate()
		var slots := {}
		for slot in BattleSkill.SLOTS:
			var skill_id := definition.skill_id(slot)
			if not skill_id.is_empty():
				slots[slot] = skill_id
		unit_refs[definition.id] = {"loadout_path": definition.loadout_path, "slots": slots,
			"base_attack": definition.base_attack, "base_defense": definition.base_defense,
			"max_energy": definition.max_energy, "energy_unit": definition.energy_unit}
		var policy := definition.enemy_policy
		if policy != null:
			unit_refs[definition.id]["enemy_policy"] = {"path": policy.resource_path,
				"skill_order": policy.skill_order.duplicate(),
				"regular_energy_budget": policy.regular_energy_budget}
	for definition in catalog.skills:
		var effects: Array[Dictionary] = []
		for effect in definition.effects:
			effects.append(effect.describe())
		skill_refs[definition.id] = {"path": definition.resource_path, "skill_type": definition.skill_type,
			"energy_cost": definition.energy_cost, "immediate": definition.immediate,
			"target_rule": BattleSkill.Target.keys()[definition.target_rule],
			"charge_cost": definition.charge_cost, "effects": effects}
		if definition.uses_counter():
			skill_refs[definition.id].merge({"counter_type": definition.counter_type, "counter_count": definition.counter_count})
	for definition in catalog.powers:
		var reactions := {}
		for reaction in definition.reactions:
			var operations: Array[Dictionary] = []
			for spec in reaction.operations:
				operations.append(spec.describe())
			reactions[reaction.id] = {"path": reaction.resource_path, "event": reaction.event,
				"scope": reaction.scope, "priority": reaction.priority, "once_per": reaction.once_per,
				"conditions": reaction.conditions.duplicate(true), "operations": operations}
		power_refs[definition.id] = {"path": definition.resource_path, "values": definition.values.duplicate(true),
			"tags": definition.tags, "reactions": reactions, "ownership": definition.ownership,
			"per_source": definition.per_source, "stack_layers": definition.stack_layers,
			"max_layers": definition.max_layers, "initial_count": definition.initial_count,
			"max_count": definition.max_count, "duration_clock": definition.duration_clock,
			"duration": definition.duration,
			"use_scope": definition.use_scope, "uses": definition.uses}
	var encounter_ref := {}
	if catalog.encounter != null:
		var setup := catalog.encounter.setup
		encounter_ref = {"id": catalog.encounter.id, "path": catalog.encounter.resource_path, "seed": catalog.encounter.seed_value,
			"enemy_seats": catalog.encounter.enemy_seats.map(func(seat: CharacterDefinition): return seat.id),
			"enemy_order": catalog.encounter.enemy_order.duplicate(),
			"hp_overrides": {} if setup == null else setup.hp_overrides.duplicate()}
	return {
		"skill_ids": skill_refs.keys(), "power_ids": power_refs.keys(),
		"opening_powers": starters, "unit_refs": unit_refs, "skill_refs": skill_refs,
		"power_refs": power_refs, "encounter": encounter_ref,
	}
