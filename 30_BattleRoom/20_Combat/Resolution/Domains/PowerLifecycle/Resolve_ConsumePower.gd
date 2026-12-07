class_name Resolve_ConsumePower
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][PowerConsume][Rev: 7] Spend the exact mounted Power adopted by its consuming rule
## @GenChain: [Accepted cover or admitted response] -> (claim the trigger or spend the captured instance's layers) -> [Updated instance and trace]
## @GenUnit: Return: Power changes on the candidate
## @Invariant: Authority: Unit Power resource consumption | LegalPath: Settle at the stage that admitted use | Never: Consume a refreshed instance for an older read


static func claim_trigger(run: BattleCandidate, admitted: Flow_ResponseAdmission.Admission, stage: String) -> void:
	var limit := admitted.reaction.once_per
	if limit == "none":
		return
	if limit == "action":
		run.action.claimed_operations[admitted.action_claim_key()] = true
	admitted.power.triggers[admitted.operation_limit_key] = admitted.history_after_claim
	run.record(stage, "power_trigger_marked", admitted.info.merged({"once_per": limit, "identity": admitted.scope_id}))


static func pay_skill_cost(run: BattleCandidate, actor: String, power_key: String, instance_id: String, stage: String) -> bool:
	var instance := BattlePowerInstance.active_at(run, "unit", actor, power_key, instance_id)
	if instance.get("source") != actor or run.action == null or run.action.actor != actor:
		return false
	var before := BattlePowerInstance.detach(run, "unit", actor, power_key, instance_id)
	var skill := run.catalog.skill(run.action.skill)
	var cost := {"reason": "skill_cost", "action_id": run.action.id, "skill": run.action.skill,
		"skill_name": skill.display_name if skill != null else run.action.skill}
	run.add_fact(BattlePowerInstance.change_fact(before, {}, cost), stage, cost)
	return true


static func spend_layer(run: BattleCandidate, contribution: Dictionary,
		stage: String, correlation: Dictionary) -> Dictionary:
	var holder: String = contribution["holder"]
	var power_key: String = contribution["power_key"]
	var ownership: String = contribution["power_ownership"]
	var cost: int = contribution["spend_layers"]
	var instance := BattlePowerInstance.active_at(run, ownership, holder, power_key, contribution["power_instance_id"])
	if cost == 0 or instance.is_empty() or instance.layers < cost:
		return {}
	var remaining: int = instance.layers - cost
	var before: Dictionary
	var after := {}
	if remaining == 0:
		before = BattlePowerInstance.detach(run, ownership, holder, power_key, instance.instance_id)
	else:
		before = instance.duplicate(true)
		instance.layers = remaining
		after = instance
	var layers := {"layers_before": before.layers, "layers_after": remaining}
	run.add_fact(BattlePowerInstance.change_fact(before, after, correlation.merged(layers)), stage)
	run.record(stage, "power_use_consumed", {"power": power_key, "holder": holder, "before": before,
		"after": after, "operation": contribution.get("operation", ""), "layers_spent": cost})
	return layers
