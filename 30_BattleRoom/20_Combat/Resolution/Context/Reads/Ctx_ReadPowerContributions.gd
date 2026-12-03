class_name Ctx_ReadPowerContributions
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][ContextRead][Rev: 3] Read the mounted operations matching one formula opening
## @GenChain: [Current table, eligible action attachments and requested value] -> (filter by holder, uses and conditions) -> [Detached contributions and layer counts]
## @GenUnit: Return: Contribution values and exact Power sources in attachment order
## @Invariant: Authority: Contribution eligibility and provenance | LegalPath: Let the consumer choose ordering and layer expansion | Never: Spend Power or cache reads across writes


static func at_opening(run: BattleCandidate, holder: String, action_id: String,
		opening: String, fact: Dictionary = {}) -> Array[Dictionary]:
	var action_powers: Dictionary = {}
	if run.action != null and run.action.id == action_id:
		action_powers = run.action.powers
	return Ctx_ReadPowerContributions.for_holder(run.catalog, run.table, holder, opening, not action_id.is_empty(), action_powers, fact)


static func for_holder(catalog: BattleCatalog, table: Dictionary, holder: String, opening: String, has_action: bool,
		action_powers: Dictionary = {}, fact: Dictionary = {}) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var unit: Dictionary = table["units"].get(holder, {})
	if not unit.is_empty():
		_append(rows, catalog, table, unit["powers"], holder, opening, has_action, fact)
		_append(rows, catalog, table, action_powers, holder, opening, has_action, fact)
	return rows


static func by_layer(instances: Array[Dictionary]) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for instance in instances:
		var fields := instance.duplicate()
		fields.erase("layers")
		for layer in range(instance["layers"]):
			rows.append(fields.merged({"layer": layer + 1}))
	return rows


static func _append(rows: Array[Dictionary], catalog: BattleCatalog, table: Dictionary, powers: Dictionary,
		holder: String, opening: String, has_action: bool, fact: Dictionary) -> void:
	for key: String in powers:
		var instance: Dictionary = powers[key]
		if instance.holder != holder or instance.layers <= 0:
			continue
		var definition := catalog.power(instance.definition)
		if definition == null:
			continue
		for slot in definition.operations.size():
			var spec := definition.operations[slot]
			if spec.timing != opening or spec.spend_layers > int(instance.layers):
				continue
			var implementation := Ctx_OpOpenings.binding(opening, spec.op)
			if implementation == null:
				continue
			var scope := "none"
			if spec.spend_when == "damage_adopted":
				scope = "damage"
			elif spec.spend_when == "action_adopted":
				if not has_action:
					continue
				scope = "action"
			var reads: Array[Dictionary] = []
			if not _conditions_pass(spec.conditions, table, holder, instance, reads, fact):
				continue
			rows.append({"operation": spec.op, "opening": opening, "operation_slot": slot, "value": implementation.contribution(spec),
				"use_scope": scope, "spend_layers": spec.spend_layers, "holder": holder, "power_key": key,
				"power_instance_id": instance.instance_id, "power_source": instance.source,
				"power_definition": definition.id, "power_ownership": instance.ownership,
				"layers": instance.layers, "conditions": reads})


static func _conditions_pass(conditions: Array, table: Dictionary, holder: String, power: Dictionary,
		reads: Array[Dictionary], fact: Dictionary) -> bool:
	for spec: Dictionary in conditions:
		var evaluation := Ctx_ConditionEvaluator.condition(spec, fact, table, holder, power)
		reads.append(evaluation)
		if not evaluation["passed"]:
			return false
	return true
