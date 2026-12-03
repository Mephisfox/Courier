class_name Progress_Turn
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Turn][Rev: 12] Settle the boundaries of each regular and inserted personal Turn
## @GenChain: [Progression boundary] -> (update identity and settle its named Resolution entry) -> [Return to the caller]
## @GenUnit: Return: Settled boundary with ordered facts | SafeOverflow: Candidate failure
## @Invariant: Authority: regular and inserted personal Turn boundaries | LegalPath: Wait for synchronous settlement before continuing | Never: Repeat a completed boundary

const STAGE := "turn_end"


static func open(run: BattleCandidate) -> void:
	var turn := BattleTurnState.active(run.table)
	turn["status"] = BattleTurnState.OPEN
	var boundary := BD_Boundary.turn_started(run.table.round, run.table.units[turn.actor].side, turn.id, turn.actor, turn.kind)
	var settled := BattleResolution.boundary(run, boundary)
	Progress_ScheduleRequestedTurns.receive(run, settled)


static func finish(run: BattleCandidate, reason: String) -> void:
	var table := run.table
	var turn := BattleTurnState.active(table)
	var actor: String = turn["actor"]
	var unit: Dictionary = table["units"][actor]
	var boundary := BD_Boundary.turn_ended(table.round, unit.side, turn.id, actor, turn.kind, reason)
	var settled := BattleResolution.boundary(run, boundary)
	if settled.error.is_empty():
		turn["status"] = BattleTurnState.CLOSED
		var closed := run.add_fact(boundary.fields.merged({"kind": "turn_finished"}), STAGE)
		UltimateCounter.on_turn_finished(run, closed)
	Progress_ScheduleRequestedTurns.receive(run, settled)


static func mark_regular_skill(turn: Dictionary, skill: BattleSkill) -> void:
	if skill.immediate:
		turn["used_skills"][skill.id] = true
	else:
		turn["status"] = BattleTurnState.FINISH


static func settle_next(context: BattleCandidate, enemy_options: BattleEnemyActionOptions) -> bool:
	var table := context.table
	var active := BattleTurnState.active(table)
	if active.get("status") == BattleTurnState.FINISH:
		finish(context, "skill")
		return true
	var ally := BattleRoundState.is_ally_round(table)
	for actor: String in table["turns"]:
		var turn := BattleTurnState.for_actor(table, actor)
		var status: String = turn["status"]
		if status == BattleTurnState.CLOSED:
			continue
		if not BattleUnitState.alive(table, actor):
			if status == BattleTurnState.PENDING:
				turn["status"] = BattleTurnState.CLOSED
			else:
				BattleTurnState.activate_actor(table, actor)
				finish(context, "defeated")
			return true
		if status == BattleTurnState.PENDING:
			BattleTurnState.activate_actor(table, actor)
			open(context)
			return true
		if not ally:
			BattleTurnState.activate_actor(table, actor)
			if enemy_options.has_legal_action(table, actor):
				return false
			context.record("turn_handoff", "enemy_skipped", {"actor": actor, "reason": "no_legal_action"})
			finish(context, "no_skill")
			return true
	BattleTurnState.activate_actor(table, "")
	if not open_actors(table).is_empty():
		return false
	table["advance_point"] = BattleRoundState.Point.ROUND_FINISH
	return true


static func open_actors(table: Dictionary) -> Array:
	return table["turns"].keys().filter(func(actor: String) -> bool:
		return BattleTurnState.for_actor(table, actor)["status"] == BattleTurnState.OPEN \
			and BattleUnitState.alive(table, actor))


static func end_by_choice(context: BattleCandidate, actor: String) -> String:
	if not BattleTurnState.can_end(context.table, actor, context.catalog):
		return "当前个人回合不能主动结束"
	BattleTurnState.activate_actor(context.table, actor)
	finish(context, "manual")
	return ""
