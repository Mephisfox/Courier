class_name ProgressManager_Progression
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Progression][Rev: 18] Advance faction and personal turns and return the stop to Session
## @GenChain: [Admitted input or completed playback] -> (advance turns and offer each ready counter once per action gap) -> [Stable action or playback window]
## @GenUnit: Return: Candidate window and ordered facts | SafeOverflow: Return failed settlement to Session for full candidate rollback
## @Invariant: Authority: Next executable phase and stable window | LegalPath: Resume pending personal Finish after inserted turns | Never: Repeat an already settled boundary after replacement

var _insertions: ProgressManager_Insertions
var _regular_action: ProgressManager_RegularAction
var _enemy_options: BattleEnemyActionOptions


class Stop:
	var window: BattleWindow
	var rejected_reason: String

	func _init(reached: BattleWindow = null, reason: String = "") -> void:
		window = reached
		rejected_reason = reason


func _init(enemy_options: BattleEnemyActionOptions, enemy: EnemyActionPattern, validator: SkillActionValidator) -> void:
	_enemy_options = enemy_options
	var admission := Progress_AdmitSkillAction.new(validator)
	_insertions = ProgressManager_Insertions.new(admission)
	_regular_action = ProgressManager_RegularAction.new(admission, enemy)


func begin(context: BattleCandidate) -> Stop:
	var settled := BattleResolution.opening(context)
	Progress_ScheduleRequestedTurns.receive(context, settled)
	return _advance(context)


func submit(context: BattleCandidate, window: BattleWindow, intent: BattleIntent) -> Stop:
	var error := _apply_choice(context, window, intent)
	if not error.is_empty():
		return Stop.new(null, error)
	return _advance(context)


func complete_playback(context: BattleCandidate) -> Stop:
	context.failure = _insertions.complete_playback(context)
	return _advance(context)


func _apply_choice(context: BattleCandidate, window: BattleWindow, intent: BattleIntent) -> String:
	if intent.kind == "ultimate" and window.allows_insertions:
		return _insertions.request_ultimate(context, intent)
	if intent.kind == "replacement" and (window.allows_insertions or window.kind == "last_chance"):
		return _insertions.request_replacement(context, intent.fallen_unit)
	if intent.kind == "accept_defeat" and window.kind == "last_chance":
		Progress_FinishBattle.accept_defeat(context)
		return ""
	if intent.kind == "end_turn" and window.kind == "action" and window.side == "ally" and intent.actor in window.actors:
		return Progress_Turn.end_by_choice(context, intent.actor)
	if intent.kind == "action" and window.kind == "action":
		return _regular_action.execute(context, window, intent)
	return "该选择不适用于当前窗口"


func opportunity(table: Dictionary) -> BattleWindow:
	if table["phase"] == "finished":
		return BattleWindow.new(table, "terminal", "")
	var side := BattleRoundState.side(table)
	var replacements := Progress_EnterReplacement.choices(table)
	if not table["playback_id"].is_empty():
		return BattleWindow.new(table, "playback", side, [], replacements)
	if not replacements.is_empty() and BattleFormation.living(table, "ally").is_empty():
		return BattleWindow.new(table, "last_chance", side, [], replacements)
	if table["advance_point"] == BattleRoundState.Point.TURNS:
		var actors := Progress_Turn.open_actors(table)
		if side == "enemy":
			actors = actors.slice(0, 1)
		return BattleWindow.new(table, "action", side, actors, replacements)
	return BattleWindow.new(table, "preparation", "")


func _advance(context: BattleCandidate) -> Stop:
	var previous_gap: BattleWindow = null
	var offered_in_gap: Array[String] = []
	while context.failure.is_empty():
		_advance_to_window(context)
		if not context.failure.is_empty():
			break
		var window := opportunity(context.table)
		if not window.allows_insertions:
			return Stop.new(window)
		if previous_gap == null or previous_gap.round_id != window.round_id \
				or previous_gap.turn_id != window.turn_id or previous_gap.turn_ids != window.turn_ids:
			offered_in_gap.clear()
		previous_gap = window
		var previous_turn_serial: int = context.table.turn_serial
		_insertions.admit_ready_counters(context, offered_in_gap)
		if not context.failure.is_empty():
			break
		if window.playback_id != context.table.playback_id:
			return Stop.new(opportunity(context.table))
		if not window.playback_id.is_empty() or context.table.turn_serial == previous_turn_serial:
			return Stop.new(window)
		# Prepare closed an ineligible insertion without playback. Recheck the resulting field.
	return Stop.new()


func _advance_to_window(context: BattleCandidate) -> void:
	while context.failure.is_empty():
		var table := context.table
		if not table["playback_id"].is_empty():
			return
		if Progress_FinishBattle.run_if_decided(context):
			return
		if BattleFormation.living(table, "ally").is_empty():
			return # Leave the waiting reserve as the last choice before defeat.
		match table["advance_point"]:
			BattleRoundState.Point.ROUND_PREPARE:
				Progress_Round.begin_round(context)
			BattleRoundState.Point.TURNS:
				if not Progress_Turn.settle_next(context, _enemy_options):
					return
			BattleRoundState.Point.ROUND_FINISH:
				Progress_Round.finish_round(context)
			BattleRoundState.Point.CYCLE_FINISH:
				Progress_Round.finish_cycle(context)
			BattleRoundState.Point.HANDOFF:
				table["advance_point"] = BattleRoundState.Point.ROUND_PREPARE
			_:
				context.failure = "战斗无法继续推进"
