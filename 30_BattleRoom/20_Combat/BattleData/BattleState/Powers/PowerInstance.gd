class_name BattlePowerInstance
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][State][Rev: 10] Own the mounted Power's identity, layer count, ordering and exact live lookup
## @GenChain: [Power definition, attachment key and previous instance] -> (apply initial or reapplication layers, refresh duration and renew identity) -> [Mounted instance and trace-ready changes]
## @GenUnit: Return: Power instance values or detached change fact
## @Invariant: Authority: Instance data shape | LegalPath: Mount on the unit or current action through its own stage | Never: Store the instance on the definition


static func key(definition: BattlePowerDefinition, holder: String, source: String) -> String:
	var parts := PackedStringArray()
	if definition.mount_location == "action":
		parts.append(_key_segment(holder))
	if definition.per_source:
		parts.append(_key_segment(source))
	parts.append(_key_segment(definition.id))
	return "/".join(parts)


static func _key_segment(id: String) -> String:
	return id.replace("%", "%25").replace("/", "%2F")


static func mount_order(instance: Dictionary) -> int:
	if instance.has("mount_order"):
		return instance.mount_order
	return _order_from_identity(instance.instance_id)


static func _order_from_identity(instance_id: String) -> int:
	# Production identities end in /step/power/serial, including on restored tables.
	var suffix := instance_id.rsplit("/", true, 3)
	if suffix.size() != 4 or suffix[2] != "power":
		return 0
	return (suffix[1].to_int() << 32) | suffix[3].to_int()


static func active_at(run: BattleCandidate, ownership: String, holder: String,
		power_key: String, instance_id: String) -> Dictionary:
	var live: Dictionary = _mounts(run, ownership, holder).get(power_key, {})
	return live if live.get("holder") == holder and live.get("instance_id") == instance_id else {}


static func detach(run: BattleCandidate, ownership: String, holder: String,
		power_key: String, instance_id: String) -> Dictionary:
	var instance := active_at(run, ownership, holder, power_key, instance_id)
	if instance.is_empty():
		return {}
	var before := instance.duplicate(true)
	_mounts(run, ownership, holder).erase(power_key)
	return before


static func _mounts(run: BattleCandidate, ownership: String, holder: String) -> Dictionary:
	if ownership == "unit":
		return run.table["units"].get(holder, {}).get("powers", {})
	if ownership == "action" and run.action != null:
		return run.action.powers
	return {}


static func make_instance(holder: String, source: String, definition: BattlePowerDefinition,
		power_key: String, instance_id: String, previous: Dictionary = {}) -> Dictionary:
	var layers := definition.initial_layers
	if definition.stack_layers and not previous.is_empty():
		var previous_layers := int(previous.layers)
		var room_left := definition.max_layers - previous_layers
		layers = previous_layers + mini(definition.layers_per_reapply, room_left)
	return {
		"holder": holder, "source": source, "definition": definition.id, "instance_id": instance_id,
		"ownership": definition.mount_location, "power_key": power_key, "mount_order": _order_from_identity(instance_id),
		"display_name": definition.display_name, "presentation": definition.presentation,
		"duration_clock": definition.duration_clock, "remaining_duration": definition.duration,
		"max_layers": definition.max_layers, "layers": layers,
		"triggers": previous.get("triggers", {}).duplicate(true),
	}


static func change_fact(before: Dictionary, after: Dictionary,
		correlation: Dictionary = {}) -> Dictionary:
	var identity := before if after.is_empty() else after
	var fact := correlation.duplicate()
	fact.merge({"kind": "power_changed", "target": identity["holder"], "source": identity["source"],
		"power_key": identity["power_key"], "power_instance_id": identity["instance_id"],
		"before": before.duplicate(true), "after": after.duplicate(true)}, true)
	return fact
