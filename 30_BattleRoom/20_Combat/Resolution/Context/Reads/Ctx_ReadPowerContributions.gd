class_name Ctx_ReadPowerContributions
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][ContextRead][Rev: 2] Read one eligible contribution per mounted Power
## @GenChain: [Current table, eligible action attachments and requested value] -> (filter by holder, uses and conditions) -> [Detached contributions and layer counts]
## @GenUnit: Return: Contribution values and exact Power sources in attachment order
## @Invariant: Authority: Contribution eligibility and provenance | LegalPath: Let the consumer choose ordering and layer expansion | Never: Spend Power or cache reads across writes


static func at_opening(run: BattleCandidate, holder: String, action_id: String,
		value_id: String, fact: Dictionary = {}) -> Array[Dictionary]:
	var action_powers: Dictionary = {}
	if run.action != null and run.action.id == action_id:
		action_powers = run.action.powers
	return Ctx_ReadPowerContributions.for_holder(run.table, holder, value_id, not action_id.is_empty(), action_powers, fact)


static func for_holder(table: Dictionary, holder: String, value_id: String, has_action: bool,
		action_powers: Dictionary = {}, fact: Dictionary = {}) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var unit: Dictionary = table["units"].get(holder, {})
	if not unit.is_empty():
		_append(rows, table, unit["powers"], holder, value_id, has_action, fact)
		_append(rows, table, action_powers, holder, value_id, has_action, fact)
	return rows


static func in_key_order(instances: Array[Dictionary]) -> Array[Dictionary]:
	var ordered := instances.duplicate()
	ordered.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		if left["power_ownership"] != right["power_ownership"]:
			return left["power_ownership"] == "unit"
		return left["power_key"] < right["power_key"])
	return ordered


static func by_layer(instances: Array[Dictionary]) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for instance in instances:
		var fields := instance.duplicate()
		fields.erase("layers")
		for layer in range(instance["layers"]):
			rows.append(fields.merged({"layer": layer + 1}))
	return rows


static func _append(rows: Array[Dictionary], table: Dictionary, powers: Dictionary,
		holder: String, value_id: String, has_action: bool, fact: Dictionary) -> void:
	for key: String in powers:
		var instance: Dictionary = powers[key]
		if instance["holder"] != holder or instance["layers"] <= 0 or not instance["values"].has(value_id):
			continue
		var scope: String = instance["use_scope"]
		if (scope != "none" and instance["remaining_uses"] <= 0) or (scope == "action" and not has_action):
			continue
		var authored: Variant = instance["values"][value_id]
		var value: Variant = authored.get("value") if authored is Dictionary else authored
		var reads: Array[Dictionary] = []
		if authored is Dictionary and not _conditions_pass(authored.get("conditions", []), table, holder, instance, reads, fact):
			continue
		rows.append({"value_id": value_id, "value": value.duplicate() if value is Array or value is PackedStringArray else value,
			"use_scope": scope,
			"holder": holder, "power_key": key, "power_instance_id": instance["instance_id"],
			"power_source": instance["source"], "power_definition": instance["definition"],
			"power_ownership": instance["ownership"], "layers": instance["layers"], "conditions": reads})


static func _conditions_pass(conditions: Array, table: Dictionary, holder: String, power: Dictionary,
		reads: Array[Dictionary], fact: Dictionary) -> bool:
	for spec: Dictionary in conditions:
		var evaluation := Ctx_ConditionEvaluator.condition(spec, fact, table, holder, power)
		reads.append(evaluation)
		if not evaluation["passed"]:
			return false
	return true
