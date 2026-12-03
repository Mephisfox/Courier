class_name Progress_ScheduleRequestedTurns
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][TurnScheduling][Rev: 1] Admit additional personal turns at the progression boundary
## @GenChain: [Turn requests submitted during resolution] -> (recheck side, closed turn and presence) -> [New pending turn or rejection]
## @GenUnit: Return: Scheduled personal turns with request identities
## @Invariant: Authority: Admission of requested turns | LegalPath: Read committed-to-candidate state at handoff | Never: Grant an immediate skill use


static func run(context: BattleCandidate) -> void:
	var table := context.table
	for request in context.requests.take_turn_requests():
		var actor: String = request["actor"]
		var reason := _ineligible(table, actor)
		if not reason.is_empty():
			context.record("turn_handoff", "turn_request_rejected", request.merged({"reason": reason}), "communication")
			continue
		var turn := BattleTurnState.schedule_regular(table, actor)
		context.record("turn_handoff", "turn_scheduled", request.merged({"granted_turn_id": turn["id"]}), "communication")


static func _ineligible(table: Dictionary, actor: String) -> String:
	if table["advance_point"] != BattleRoundState.Point.TURNS:
		return "outside_personal_turns"
	if not BattleFormation.seated(table, actor) or not BattleUnitState.alive(table, actor):
		return "actor_unavailable"
	if table["units"][actor]["side"] != BattleRoundState.side(table):
		return "outside_active_side"
	return "" if BattleTurnState.for_actor(table, actor).get("status") == BattleTurnState.CLOSED else "turn_not_closed"
