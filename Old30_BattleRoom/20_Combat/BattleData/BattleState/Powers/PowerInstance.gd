class_name BattlePowerInstance
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][State][Rev: 7] Own the shared Power instance shape, keys and exact live lookup
## @GenChain: [Power definition, attachment key and previous instance] -> (apply merge rules and renew instance identity) -> [Mounted instance and trace-ready changes]
## @GenUnit: Return: Power instance values or detached change fact
## @Invariant: Authority: Instance data shape | LegalPath: Mount on the unit or current action through its own stage | Never: Store the instance on the definition


static func key(definition: BattlePowerDefinition, holder: String, source: String, action_scope := false) -> String:
	var parts := PackedStringArray()
	if action_scope or definition.ownership == "action":
		parts.append(_key_segment(holder))
	if definition.per_source:
		parts.append(_key_segment(source))
	parts.append(_key_segment(definition.id))
	return "/".join(parts)


static func _key_segment(id: String) -> String:
	return id.replace("%", "%25").replace("/", "%2F")


static func active_at(run: BattleCandidate, ownership: String, holder: String,
		power_key: String, instance_id: String) -> Dictionary:
	var powers: Dictionary = {}
	if ownership == "unit":
		powers = run.table["units"].get(holder, {}).get("powers", {})
	elif ownership == "action" and run.action != null:
		powers = run.action.powers
	var live: Dictionary = powers.get(power_key, {})
	return live if live.get("instance_id") == instance_id else {}


static func make_instance(holder: String, source: String, definition: BattlePowerDefinition,
		power_key: String, instance_id: String, previous: Dictionary = {}) -> Dictionary:
	var layers := 1
	var count := definition.initial_count
	if definition.stack_layers:
		layers = mini(int(previous.get("layers", 0)) + 1, definition.max_layers)
		count = int(previous.get("count", count))
	return {
		"holder": holder, "source": source, "definition": definition.id, "instance_id": instance_id,
		"ownership": definition.ownership, "power_key": power_key,
		"display_name": definition.display_name, "presentation": definition.presentation,
		"duration_clock": definition.duration_clock, "remaining_duration": definition.duration,
		"use_scope": definition.use_scope, "remaining_uses": definition.uses,
		"values": definition.values.duplicate(true), "max_layers": definition.max_layers,
		"layers": layers, "count": count, "max_count": definition.max_count,
		"used_in_action_id": "",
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
