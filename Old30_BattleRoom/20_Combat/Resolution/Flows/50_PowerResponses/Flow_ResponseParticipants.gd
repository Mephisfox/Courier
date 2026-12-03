class_name Flow_ResponseParticipants
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][PowerResponse][Rev: 2] Capture eligible mounted participants or the fact's one departing instance
## @GenChain: [Published fact and declared participant scopes] -> (capture matching reactions in seat and mount order or read the exact departure) -> [Response candidates]
## @GenUnit: Return: Ordered candidates whose live memberships can be checked again after earlier responses
## @Invariant: Authority: Participant discovery | LegalPath: Query the table and current action attachments | Never: Execute operations or consume trigger counts


static func capture(run: BattleCandidate, contract: Dictionary, event: Dictionary) -> Array[Dictionary]:
	var callbacks: Array[Dictionary] = []
	var event_name: String = contract.event
	var allowed := Ctx_FactContractIndex.scopes(contract)
	if contract.has("detached_participant"):
		var departed: Dictionary = event[contract.detached_participant].merged(event.departure_changes, true)
		departed.make_read_only()
		_append_power(callbacks, run.catalog, departed, event_name, allowed)
		for callback in callbacks:
			callback["departed"] = departed
		return callbacks
	var target_field: String = contract.target_field
	var table := run.table
	var holders := BattleFormation.living(table, "ally") + BattleFormation.living(table, "enemy")
	if not String(table["reserve"]).is_empty():
		holders.append(table["reserve"])
	for id in [event.get("source", ""), event.get(target_field, "")]:
		if table["units"].has(id) and id not in holders:
			holders.append(id)
	for holder: String in holders:
		var eligible := allowed.filter(func(scope): return scope_error(scope, holder, table, event, target_field).is_empty())
		var unit: Dictionary = table["units"][holder]
		for power: Dictionary in unit["powers"].values():
			_append_power(callbacks, run.catalog, power, event_name, eligible)
		if run.action != null:
			for key: String in run.action.powers:
				var instance: Dictionary = run.action.powers[key]
				if instance["holder"] == holder:
					_append_power(callbacks, run.catalog, instance, event_name, eligible)
	return callbacks


static func _append_power(callbacks: Array[Dictionary], catalog: BattleCatalog, instance: Dictionary,
		event_name: String, eligible_scopes: Array) -> void:
	var definition := catalog.power(instance["definition"])
	if definition == null:
		return
	for index in definition.reactions.size():
		var reaction := definition.reactions[index]
		if reaction.event == event_name and reaction.scope in eligible_scopes:
			callbacks.append({"reaction": reaction, "reaction_index": index, "holder": instance["holder"],
				"source": instance["source"], "priority": reaction.priority, "order": callbacks.size(),
				"power_id": definition.id, "power_resource_path": definition.resource_path,
				"power_key": instance.power_key, "instance_id": instance["instance_id"], "ownership": instance["ownership"]})


static func scope_error(scope: String, holder: String, table: Dictionary, event: Dictionary, target_field: String) -> String:
	match scope:
		"expired_instance": return ""
		"source": return "" if holder == event.get("source") else "holder_is_not_source"
		"target": return "" if holder == event.get(target_field) else "holder_is_not_target"
		"field_and_reserve":
			if holder == table["reserve"]:
				return ""
	if not BattleUnitState.alive(table, holder):
		return "holder_defeated"
	return "" if BattleFormation.seated(table, holder) else "holder_off_field"


static func ordered(captured: Array[Dictionary]) -> Array[Dictionary]:
	var sorted := captured.duplicate()
	sorted.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		if left.priority == right.priority:
			return left.order < right.order
		return left.priority < right.priority)
	return sorted
