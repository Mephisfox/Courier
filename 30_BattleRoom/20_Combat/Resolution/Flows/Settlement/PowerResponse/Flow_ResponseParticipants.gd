class_name Flow_ResponseParticipants
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][PowerResponse][Rev: 3] Capture eligible mounted participants or the fact's one departing instance
## @GenChain: [Published fact and declared participant scopes] -> (collect matching mounts, order by installation, or read the exact departure) -> [Response candidates]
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
	var mounts: Array[Dictionary] = []
	for holder: String in holders:
		var eligible := allowed.filter(func(scope): return scope_error(scope, holder, table, event, target_field).is_empty())
		var unit: Dictionary = table["units"][holder]
		for power: Dictionary in unit["powers"].values():
			mounts.append({"instance": power, "scopes": eligible})
		if run.action != null:
			for key: String in run.action.powers:
				var instance: Dictionary = run.action.powers[key]
				if instance["holder"] == holder:
					mounts.append({"instance": instance, "scopes": eligible})
	mounts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return BattlePowerInstance.mount_order(a.instance) < BattlePowerInstance.mount_order(b.instance))
	for mount in mounts:
		_append_power(callbacks, run.catalog, mount.instance, event_name, mount.scopes)
	return callbacks


static func _append_power(callbacks: Array[Dictionary], catalog: BattleCatalog, instance: Dictionary,
		event_name: String, eligible_scopes: Array) -> void:
	var definition := catalog.power(instance["definition"])
	if definition == null:
		return
	for index in definition.operations.size():
		var reaction := definition.operations[index]
		if reaction.timing == event_name and reaction.scope in eligible_scopes:
			callbacks.append({"reaction": reaction, "reaction_index": index, "holder": instance["holder"],
				"source": instance["source"], "power_id": definition.id, "power_resource_path": definition.resource_path,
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
