class_name Progress_EnterReplacement
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][ReplacementEnter][Rev: 10] Insert the one reserve replacement when the player chooses it
## @GenChain: [Chosen fallen seat and waiting reserve] -> (fill the fixed slot through formation and settle unit_entered) -> [Original progression with the reserve on field]
## @GenUnit: Return: Empty on completion | SafeOverflow: Return failure for candidate rollback
## @Invariant: Authority: Replacement identity, seating and entry effects | LegalPath: Write the seat before dispatch and drain only after all entry rules return | Never: Execute a personal turn or consume the paused continuation

const STAGE := "replacement"



static func choices(table: Dictionary) -> Array:
	if table["reserve"].is_empty() or BattleInsertionState.insertion_reserved(table, "replacement"):
		return []
	return BattleFormation.fallen_allies(table)


func execute(run: BattleCandidate, request: Dictionary) -> String:
	var table := run.table
	var reserve: String = table["reserve"]
	var target: String = request["fallen_unit"]
	var slot := BattleFormation.fill_fallen_ally_seat(table, target)
	if slot < 0:
		return "replacement_unavailable"
	var insertion := {"replacement_id": request["request_id"], "resume_turn_id": BattleTurnState.turn_id(table)}
	table["replacement_execution"] = insertion
	var boundary := BD_Boundary.unit_entered(reserve, target, slot, insertion.replacement_id, insertion.resume_turn_id)
	run.record(STAGE, "reserve_entered", boundary.fields)
	var settled := BattleResolution.boundary(run, boundary)
	table.erase("replacement_execution")
	Progress_ScheduleRequestedTurns.receive(run, settled)
	if run.failure.is_empty():
		run.record(STAGE, "replacement_resumed", insertion)
	return run.failure
