class_name Resolve_ConsumePower
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][PowerConsume][Rev: 7] Spend the exact mounted Power adopted by its consuming rule
## @GenChain: [Allocation, adopted formula or action use] -> (settle the captured instance's layer, damage charge or action charge) -> [Updated instance and trace]
## @GenUnit: Return: Power changes on the candidate
## @Invariant: Authority: Unit Power resource consumption | LegalPath: Settle at the stage that admitted use | Never: Consume a refreshed instance for an older read


static func claim_trigger(run: BattleCandidate, admitted: Flow_ResponseAdmission.Admission, stage: String) -> void:
	var limit := admitted.reaction.once_per
	if limit == "none":
		return
	if limit == "action":
		run.action.claimed_operations[[admitted.holder, admitted.info.power_key, admitted.slot]] = true
	admitted.power.triggers[admitted.slot] = {"group_id": admitted.group, "ids": admitted.seen + [admitted.trigger_id]}
	run.record(stage, "power_trigger_marked", admitted.info.merged({"once_per": limit, "identity": admitted.trigger_id}))


static func spend_layer(run: BattleCandidate, contribution: Dictionary,
		stage: String, correlation: Dictionary) -> Dictionary:
	var holder: String = contribution["holder"]
	var power_key: String = contribution["power_key"]
	var ownership: String = contribution["power_ownership"]
	var cost: int = contribution["spend_layers"]
	var instance := BattlePowerInstance.active_at(run, ownership, holder, power_key, contribution["power_instance_id"])
	if cost == 0 or instance.is_empty() or instance.layers < cost:
		return {}
	var powers: Dictionary = run.action.powers if ownership == "action" else run.table.units[holder].powers
	var before := instance.duplicate(true)
	instance["layers"] -= cost
	if instance["layers"] == 0:
		powers.erase(power_key)
	var layers := {"layers_before": before["layers"], "layers_after": instance["layers"]}
	var after: Dictionary = powers.get(power_key, {})
	run.add_fact(BattlePowerInstance.change_fact(before, after, correlation.merged(layers)), stage)
	run.record(stage, "power_use_consumed", {"power": power_key, "holder": holder, "before": before,
		"after": after, "operation": contribution.get("operation", ""), "layers_spent": cost})
	return layers


static func mark_action_uses(run: BattleCandidate, holder: String, contributions: Array, stage: String) -> void:
	for contribution: Dictionary in contributions:
		mark_action_use(run, holder, contribution, stage)


static func spend_hit_use(run: BattleCandidate, contribution: Dictionary, stage: String) -> bool:
	match contribution.use_scope:
		"damage":
			return not spend_layer(run, contribution, stage, {"damage_id": run.current_damage_id()}).is_empty()
		"action":
			mark_action_use(run, contribution.holder, contribution, stage)
	return false


static func mark_action_use(run: BattleCandidate, holder: String, contribution: Dictionary, stage: String) -> void:
	if run.action == null or contribution.use_scope != "action":
		return
	var key := [contribution.power_instance_id, contribution.operation_slot]
	if not run.action.adopted_operations.has(key):
		run.action.adopted_operations[key] = contribution
		run.record(stage, "power_action_marked", {"power": contribution.power_key, "holder": holder, "operation": contribution.operation})


static func finish_action(run: BattleCandidate, action_id: String) -> void:
	if run.action == null or run.action.id != action_id:
		return
	for contribution: Dictionary in run.action.adopted_operations.values():
		spend_layer(run, contribution, "action_finish", {"action_id": action_id})
	run.action.adopted_operations.clear()
