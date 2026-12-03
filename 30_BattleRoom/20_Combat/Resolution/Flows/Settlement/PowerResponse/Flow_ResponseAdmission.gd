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
	var slot: String
	var group: String
	var seen: Array
	var trigger_id: String


static func recheck(run: BattleCandidate, fact: PR_PublishedFact, participant: Dictionary) -> Admission:
	var reaction: BattleOperationSpec = participant.reaction
	var holder: String = participant.holder
	var power: Dictionary
	if reaction.scope == "expired_instance":
		power = participant.departed.duplicate(true)
	else:
		power = BattlePowerInstance.active_at(run, participant.ownership, holder, participant.power_key, participant.instance_id)
	var info := _reaction_info(participant, fact.fields)
	var reason := Flow_ResponseParticipants.scope_error(reaction.scope, holder, run.table, fact.fields, fact.contract.target_field)
	if power.is_empty():
		reason = "power_no_longer_active"
	elif reaction.spend_layers > int(power.layers):
		reason = "insufficient_layers"
	var limit := reaction.once_per
	var trigger_id := _trigger_key(run, limit) if limit != "none" else ""
	var slot := "%d/%s" % [int(participant.reaction_index), limit]
	var group := trigger_id
	if limit in ["action", "damage"]:
		group = run.attempt_id
	elif limit == "turn":
		group = run.table.round_id
	var seen: Array = []
	if limit != "none" and reason.is_empty():
		var previous: Dictionary = power.triggers.get(slot, {})
		if limit == "action" and run.action != null and run.action.claimed_operations.has([holder, participant.power_key, slot]):
			reason = "trigger_limit_reached"
		if previous.get("group_id") == group:
			seen = previous.ids
		if trigger_id.is_empty():
			reason = "trigger_scope_unavailable"
		elif trigger_id in seen:
			reason = "trigger_limit_reached"
	if not reason.is_empty():
		run.record(fact.contract.stage, "reaction_ineligible", info.merged({"reason": reason, "filter": "before_evaluation",
			"holder_hp": run.table.units[holder].hp}))
		return null
	var admitted := Admission.new()
	admitted.holder = holder
	admitted.power = power
	admitted.info = info
	admitted.reaction = reaction
	admitted.slot = slot
	admitted.group = group
	admitted.seen = seen
	admitted.trigger_id = trigger_id
	return admitted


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


static func _trigger_key(run: BattleCandidate, limit: String) -> String:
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
