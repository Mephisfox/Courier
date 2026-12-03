class_name Flow_ResponseAdmission
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][PowerResponse][Rev: 1] Recheck a captured mount and claim its trigger in the live candidate
## @GenChain: [Frozen fact and captured mount] -> (recheck identity, evaluate operands, claim limit) -> [One admitted response]
## @GenUnit: Return: Eligible instance or traceable rejection
## @Invariant: Authority: Live response admission | LegalPath: Claim before nested execution | Never: Spend a failed condition


class Admission:
	var holder: String
	var power: Dictionary
	var info: Dictionary
	var reaction: BattleEventReaction
	var slot: String
	var group: String
	var seen: Array
	var trigger_id: String


static func recheck(run: BattleCandidate, fact: PR_PublishedFact, participant: Dictionary) -> Admission:
	var reaction: BattleEventReaction = participant.reaction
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
	var limit := reaction.once_per
	var trigger_id := _trigger_key(run, limit) if limit != "none" else ""
	var slot := "%s/%s" % [reaction.id, limit]
	var group := trigger_id
	if limit in ["action", "damage"]:
		group = run.attempt_id
	elif limit == "turn":
		group = run.table.round_id
	var seen: Array = []
	if limit != "none" and reason.is_empty():
		var previous: Dictionary = power.get("triggers", {}).get(slot, {})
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
	var reaction: BattleEventReaction = admitted.reaction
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


static func claim(run: BattleCandidate, fact: PR_PublishedFact, admitted: Admission) -> bool:
	if not run.begin_response(admitted.info):
		return false
	if admitted.reaction.once_per != "none":
		admitted.power.triggers[admitted.slot] = {"group_id": admitted.group, "ids": admitted.seen + [admitted.trigger_id]}
		run.record(fact.contract.stage, "power_trigger_marked", admitted.info.merged({
			"once_per": admitted.reaction.once_per, "identity": admitted.trigger_id}))
	return true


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
	var reaction: BattleEventReaction = callback["reaction"]
	var info := {"trigger_fact_sequence": event["fact_sequence"],
		"power_id": callback["power_id"], "power_resource_path": callback["power_resource_path"],
		"power_key": callback["power_key"], "power_instance_id": callback["instance_id"], "power_ownership": callback["ownership"],
		"holder": callback["holder"], "source": callback["source"], "reaction_id": reaction.id,
		"reaction_name": reaction.display_name, "reaction_resource_path": reaction.resource_path,
		"reaction_index": callback["reaction_index"], "scope": reaction.scope, "priority": reaction.priority}
	for field in ["selected_target", "requested_target", "recipient",
			"defeated_unit", "entered_unit", "displaced_unit", "share_id", "guard_share", "share_power_instance_id"]:
		if event.has(field):
			info[field] = event[field]
	return info
