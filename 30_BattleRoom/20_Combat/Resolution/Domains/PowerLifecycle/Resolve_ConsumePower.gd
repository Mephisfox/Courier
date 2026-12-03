class_name Resolve_ConsumePower
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][PowerConsume][Rev: 6] Spend the exact mounted Power adopted by its consuming rule
## @GenChain: [Allocation, adopted formula or action use] -> (settle the captured instance's layer, damage charge or action charge) -> [Updated instance and trace]
## @GenUnit: Return: Power changes on the candidate
## @Invariant: Authority: Unit Power resource consumption | LegalPath: Settle at the stage that admitted use | Never: Consume a refreshed instance for an older read


static func spend_layer(run: BattleCandidate, contribution: Dictionary,
		stage: String, correlation: Dictionary) -> Dictionary:
	var holder: String = contribution["holder"]
	var power_key: String = contribution["power_key"]
	var instance := BattlePowerInstance.active_at(run, "unit", holder, power_key, contribution["power_instance_id"])
	if instance.is_empty() or instance["layers"] <= 0:
		return {}
	var powers: Dictionary = run.table["units"][holder]["powers"]
	var before := instance.duplicate(true)
	instance["layers"] -= 1
	if instance["layers"] == 0:
		powers.erase(power_key)
	var layers := {"layers_before": before["layers"], "layers_after": instance["layers"]}
	run.add_fact(BattlePowerInstance.change_fact(before, powers.get(power_key, {}), correlation.merged(layers)), stage)
	return layers


static func mark_action_uses(run: BattleCandidate, holder: String, contributions: Array, stage: String) -> void:
	for contribution: Dictionary in contributions:
		mark_action_use(run, holder, contribution, stage)


static func spend_hit_use(run: BattleCandidate, contribution: Dictionary, stage: String) -> bool:
	if contribution.power_ownership != "unit":
		return false
	var holder: Dictionary = run.table.units.get(contribution.holder, {})
	if holder.is_empty():
		return false
	return consume_damage_use(run, holder, contribution, stage)


static func mark_action_use(run: BattleCandidate, holder: String,
		contribution: Dictionary, stage: String) -> void:
	var key: String = contribution["power_key"]
	var instance := BattlePowerInstance.active_at(run, "unit", holder, key, contribution["power_instance_id"])
	if not instance.is_empty():
		_mark_action_use(run, holder, key, instance, stage)


static func consume_damage_use(run: BattleCandidate, holder: Dictionary,
		read: Dictionary, stage: String) -> bool:
	var powers: Dictionary = holder["powers"]
	var key: String = read["power_key"]
	var instance := BattlePowerInstance.active_at(run, "unit", holder["id"], key, read["power_instance_id"])
	if instance.is_empty():
		return false
	match instance["use_scope"]:
		"damage":
			_consume(run, powers, key, stage, "damage", run.current_damage_id())
		"action":
			_mark_action_use(run, holder["id"], key, instance, stage)
		_:
			return false
	return true


static func _mark_action_use(run: BattleCandidate, holder: String,
		key: String, instance: Dictionary, stage: String) -> void:
	var action_id := run.current_action_id()
	if not action_id.is_empty() and instance["used_in_action_id"] != action_id:
		var before := instance.duplicate(true)
		instance["used_in_action_id"] = action_id
		run.record(stage, "power_action_marked", {"power": key,
			"holder": holder, "before": before, "after": instance})


static func finish_action(run: BattleCandidate, action_id: String) -> void:
	for unit: Dictionary in run.table["units"].values():
		var powers: Dictionary = unit["powers"]
		for power_key: String in powers.keys():
			var instance: Dictionary = powers[power_key]
			if instance["use_scope"] == "action" and instance["used_in_action_id"] == action_id:
				_consume(run, powers, power_key, "action_finish", "action", action_id)


static func _consume(run: BattleCandidate, powers: Dictionary, power_key: String,
		stage: String, scope: String, id: String) -> void:
	var instance: Dictionary = powers[power_key]
	var before := instance.duplicate(true)
	instance["used_in_action_id"] = ""
	instance["remaining_uses"] -= 1
	if instance["remaining_uses"] == 0:
		powers.erase(power_key)
	run.add_fact(BattlePowerInstance.change_fact(before, powers.get(power_key, {})), stage)
	run.record(stage, "power_use_consumed", {"power": power_key, "holder": before["holder"],
		"scope": scope, "identity": id, "before": before, "after": powers.get(power_key, {})})
