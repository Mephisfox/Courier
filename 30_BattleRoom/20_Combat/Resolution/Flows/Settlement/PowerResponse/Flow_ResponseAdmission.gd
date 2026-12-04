class_name Flow_ResponseAdmission
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][PowerResponse][Rev: 3] Recheck a captured mount against the live candidate
## @GenChain: [Frozen fact and captured mount] -> (recheck identity, limit and conditions) -> [One admitted response]
## @GenUnit: Return: Eligible instance or traceable rejection
## @Invariant: Authority: Live response admission | LegalPath: Deliver the eligible opportunity to its settlement | Never: Spend a layer


class Admission:
	var holder: String
	var power: Dictionary
	var info: Dictionary
	var reaction: BattleOperationSpec
	var operation_limit_key: String
	var scope_id: String
	var history_after_claim: Dictionary

	func action_claim_key() -> Array:
		# A remount in the same Action keeps the same holder, Power key and Op slot.
		return [holder, info.power_key, operation_limit_key]


static func recheck(run: BattleCandidate, fact: PR_PublishedFact, participant: Dictionary) -> Admission:
	var reaction: BattleOperationSpec = participant.reaction
	var holder: String = participant.holder
	var power: Dictionary
	if reaction.scope == "expired_instance":
		power = participant.departed.duplicate(true)
	else:
		power = BattlePowerInstance.active_at(run, participant.ownership, holder, participant.power_key, participant.instance_id)
	var admitted := Admission.new()
	admitted.holder = holder
	admitted.power = power
	admitted.info = _reaction_info(participant, fact.fields)
	admitted.reaction = reaction
	var reason := Flow_ResponseParticipants.scope_error(reaction.scope, holder, run.table, fact.fields, fact.contract.target_field)
	if power.is_empty():
		reason = "power_no_longer_active"
	elif reaction.spend_layers > int(power.layers):
		reason = "insufficient_layers"
	elif reason.is_empty():
		reason = _check_trigger_limit(run, admitted)
	if not reason.is_empty():
		run.record(fact.contract.stage, "reaction_ineligible", admitted.info.merged({"reason": reason, "filter": "before_evaluation",
			"holder_hp": run.table.units[holder].hp}))
		return null
	return admitted


static func _check_trigger_limit(run: BattleCandidate, admitted: Admission) -> String:
	var limit := admitted.reaction.once_per
	if limit == "none":
		return ""
	admitted.scope_id = _current_scope_id(run, limit)
	if admitted.scope_id.is_empty():
		return "trigger_scope_unavailable"

	admitted.operation_limit_key = "%d/%s" % [admitted.info.reaction_index, limit]
	if limit == "action" and run.action.claimed_operations.has(admitted.action_claim_key()):
		return "trigger_limit_reached"

	var history_group_id := admitted.scope_id
	if limit in ["action", "damage"]:
		history_group_id = run.attempt_id
	elif limit == "turn":
		history_group_id = run.table.round_id
	var history: Dictionary = admitted.power.triggers.get(admitted.operation_limit_key, {})
	var used_scope_ids: Array = history.ids if history.get("group_id") == history_group_id else []
	if admitted.scope_id in used_scope_ids:
		return "trigger_limit_reached"
	admitted.history_after_claim = {"group_id": history_group_id, "ids": used_scope_ids + [admitted.scope_id]}
	return ""


static func conditions_pass(run: BattleCandidate, fact: PR_PublishedFact, admitted: Admission) -> bool:
	var reaction: BattleOperationSpec = admitted.reaction
	var reads: Array[Dictionary] = []
	var passed := true
	for condition in reaction.conditions:
		var reading := Ctx_ConditionEvaluator.condition(condition, fact.fields, run.table, admitted.holder, admitted.power)
		reads.append(reading)
		if not reading.passed:
			passed = false
			break
	run.record(fact.contract.stage, "reaction_conditions", admitted.info.merged({"conditions": reads,
		"condition_count": reaction.conditions.size(), "passed": passed}))
	return passed


static func origin(run: BattleCandidate, fact: PR_PublishedFact, admitted: Admission, index: int) -> Dictionary:
	return admitted.info.merged({"kind": "reaction", "operation_index": index, "event": fact.contract.event,
		"event_id": run.current_event_id(), "action_id": run.current_action_id(), "damage_id": run.current_damage_id()})


static func _current_scope_id(run: BattleCandidate, limit: String) -> String:
	match limit:
		"cycle": return str(BattleRoundState.cycle(run.table)) if not str(run.table["round_id"]).is_empty() else ""
		"round": return run.table["round_id"]
		"turn": return BattleTurnState.turn_id(run.table)
		"action": return run.current_action_id()
		"damage": return run.current_damage_id()
	return ""


static func _reaction_info(callback: Dictionary, event: Dictionary) -> Dictionary:
	var reaction: BattleOperationSpec = callback["reaction"]
	var info := {"trigger_fact_sequence": event["fact_sequence"],
		"power_id": callback["power_id"], "power_resource_path": callback["power_resource_path"],
		"power_key": callback["power_key"], "power_instance_id": callback["instance_id"], "power_ownership": callback["ownership"],
		"holder": callback["holder"], "source": callback["source"], "reaction_id": reaction.resource_name if not reaction.resource_name.is_empty() else reaction.op,
		"reaction_name": reaction.resource_name if not reaction.resource_name.is_empty() else reaction.op, "reaction_resource_path": reaction.resource_path,
		"reaction_index": callback["reaction_index"], "scope": reaction.scope, "once_per": reaction.once_per, "operation": reaction.op}
	for field in ["selected_target", "requested_target", "recipient",
			"defeated_unit", "entered_unit", "displaced_unit", "share_id", "guard_share", "share_power_instance_id"]:
		if event.has(field):
			info[field] = event[field]
	return info
