class_name Progress_Round
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Round][Rev: 11] Settle the boundaries of each faction Round and cycle
## @GenChain: [Progression boundary] -> (update identity and settle its named Resolution entry) -> [Return to the caller]
## @GenUnit: Return: Settled boundary with ordered facts | SafeOverflow: Candidate failure
## @Invariant: Authority: faction Round and cycle boundaries | LegalPath: Wait for synchronous settlement before continuing | Never: Repeat a completed boundary

const STAGE := "round_end"


static func begin_round(run: BattleCandidate) -> void:
	var table := run.table
	var opening: bool = table["round"] == 0
	BattleRoundState.begin_round(table)
	var side := BattleRoundState.side(table)
	var actors := BattleFormation.living(table, side)
	if side == "enemy":
		actors = []
		for id: String in run.catalog.encounter.enemy_order:
			var actor := "e:" + id
			if BattleUnitState.alive(table, actor):
				actors.append(actor)
	BattleTurnState.schedule(table, actors)
	var boundary := BD_Boundary.round_started(table.round, side, opening)
	var settled := BattleResolution.boundary(run, boundary)
	Progress_ScheduleRequestedTurns.receive(run, settled)


static func finish_round(run: BattleCandidate) -> void:
	var table := run.table
	BattleTurnState.activate_actor(table, "")
	var side := BattleRoundState.side(table)
	var boundary := BD_Boundary.round_ended(table.round, side)
	var settled := BattleResolution.boundary(run, boundary)
	if settled.error.is_empty():
		run.add_fact(boundary.fields.merged({"kind": "round_finished"}), STAGE)
		table["advance_point"] = BattleRoundState.Point.HANDOFF if side == "ally" else BattleRoundState.Point.CYCLE_FINISH
	Progress_ScheduleRequestedTurns.receive(run, settled)


static func finish_cycle(run: BattleCandidate) -> void:
	var table := run.table
	var boundary := BD_Boundary.cycle_ended(table.round, BattleRoundState.cycle(table))
	var settled := BattleResolution.boundary(run, boundary)
	if settled.error.is_empty():
		table["advance_point"] = BattleRoundState.Point.HANDOFF
	Progress_ScheduleRequestedTurns.receive(run, settled)
