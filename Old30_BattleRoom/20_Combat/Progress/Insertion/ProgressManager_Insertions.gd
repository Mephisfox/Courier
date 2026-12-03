class_name ProgressManager_Insertions
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Insertion][Rev: 5] Bind one target per reservation and resume its captured window
## @GenChain: [Reservation or playback receipt] -> (drain each window in order, finish its captured Turn and resume its parent) -> [Child playback or ordinary progression]
## @GenUnit: Return: Next candidate window or a failure for Session rollback
## @Invariant: Authority: Window continuations | LegalPath: Finish children before draining the parent's remaining requests | Never: Close a different inserted Turn

const STAGE := "turn_handoff"

var _admission: Progress_AdmitSkillAction
var _ultimate: Progress_InsertUltimate
var _replacement := Progress_EnterReplacement.new()


func _init(admission: Progress_AdmitSkillAction) -> void:
	_admission = admission
	_ultimate = Progress_InsertUltimate.new(admission)


func request_ultimate(context: BattleCandidate, intent: BattleIntent) -> String:
	var table := context.table
	if table["units"].get(intent.actor, {}).get("side", "") != "ally" or intent.decision_source != "player":
		return "当前输入不能为该角色预约大招"
	var request := {"kind": "ultimate", "actor": intent.actor, "skill": intent.skill, "selected_target": intent.selected_target}
	return _admit_ultimate(context, request)


func _admit_ultimate(context: BattleCandidate, request: Dictionary, target_draw: Dictionary = {}) -> String:
	var table := context.table
	request["request_id"] = context.insertion_id("ultimate")
	var checked := _admission.check_reservation(table, request)
	context.record(Progress_InsertUltimate.STAGE, "ultimate_checked", {
		"request": request, "request_id": request.request_id, "accepted": checked["error"].is_empty(), "reason": checked["error"],
	})
	if not checked["error"].is_empty():
		return "当前角色、目标或大招不可用"
	if BattleInsertionState.insertion_reserved(table, "ultimate", request.actor):
		return "该角色已预约大招"
	if not target_draw.is_empty():
		table.rng = target_draw.rng_after
	if table["playback_id"].is_empty():
		context.failure = _execute_ultimate(context, request)
		return context.failure
	_reserve_insertion(context, request)
	return ""


func admit_ready_counters(context: BattleCandidate, offered_in_gap: Array[String]) -> void:
	var started_in_gap: bool = context.table.playback_id.is_empty()
	_offer_ready(context, offered_in_gap)
	# An immediate cast may make more counters ready for its newly opened playback.
	if started_in_gap and not context.table.playback_id.is_empty() and context.failure.is_empty():
		_offer_ready(context, offered_in_gap)


func _offer_ready(context: BattleCandidate, offered_in_gap: Array[String]) -> void:
	var table := context.table
	if BattleFormation.living(table, "ally").is_empty() or BattleFormation.living(table, "enemy").is_empty():
		return
	var ready: Array[Dictionary] = []
	for unit: Dictionary in table.units.values():
		if unit.get("ultimate_counter", {}).get("remaining", -1) == 0:
			ready.append(unit)
	var registration_order := table.units.keys() as Array
	ready.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var first: Dictionary = a.ultimate_counter.ready_source
		var second: Dictionary = b.ultimate_counter.ready_source
		if first.step != second.step:
			return first.step < second.step
		if first.fact_sequence != second.fact_sequence:
			return first.fact_sequence < second.fact_sequence
		return registration_order.find(a.id) < registration_order.find(b.id))
	for unit in ready:
		var actor: String = unit.id
		if BattleInsertionState.insertion_reserved(table, "ultimate", actor):
			continue
		if table.playback_id.is_empty() and actor in offered_in_gap:
			continue
		var counter: Dictionary = unit.ultimate_counter
		var skill := context.catalog.skill(counter.skill)
		var targets := _admission.automatic_targets(context, actor, skill)
		if targets.is_empty():
			continue
		var pick := EnemyActionPattern.choose_target(table, targets)
		var request := {"kind": "ultimate", "actor": actor, "skill": skill.id,
			"selected_target": pick.target, "counter_source": counter.ready_source}
		if table.playback_id.is_empty():
			offered_in_gap.append(actor)
		_admit_ultimate(context, request, pick)
		if not context.failure.is_empty():
			return


func request_replacement(context: BattleCandidate, fallen_unit: String) -> String:
	if fallen_unit not in Progress_EnterReplacement.choices(context.table):
		return "该站位不能补位"
	var request := {"kind": "replacement", "fallen_unit": fallen_unit, "request_id": context.insertion_id("replacement")}
	if context.table["playback_id"].is_empty():
		context.failure = _replacement.execute(context, request)
		return context.failure
	_reserve_insertion(context, request)
	return ""


func _reserve_insertion(context: BattleCandidate, request: Dictionary) -> void:
	var table := context.table
	var kind: String = request["kind"]
	BattleInsertionState.reserve(table, request)
	var playback_id: String = table["playback_id"]
	context.record(_insertion_stage(kind), kind + "_reserved", {
		"request": request, "request_id": request["request_id"], "playback_id": playback_id,
		"window": "playback",
	})


static func open_playback(context: BattleCandidate, action_id: String) -> void:
	var table := context.table
	BattleInsertionState.open_playback(table, action_id)
	context.record(STAGE, "playback_opened", {"playback_id": table["playback_id"]})


func complete_playback(context: BattleCandidate) -> String:
	var table := context.table
	var previous_id := BattleInsertionState.capture_playback(table)
	context.record(STAGE, "playback_consumed", {"playback_id": previous_id})
	return _resume_playback(context)


func _resume_playback(context: BattleCandidate) -> String:
	# Each closed window owns one FIFO. A child window finishes before the parent queue resumes.
	while not context.table["playback_continuations"].is_empty():
		var table := context.table
		var continuation: Dictionary = table["playback_continuations"].back()
		var requests: Array = continuation["requests"]
		if requests.is_empty():
			table["playback_continuations"].pop_back()
			if not continuation["finish_turn_id"].is_empty():
				_ultimate.finish(context, continuation["finish_turn_id"])
				if not context.failure.is_empty():
					return context.failure
				Progress_ScheduleRequestedTurns.run(context)
			continue
		var request: Dictionary = requests.pop_front()
		if not _try_queued_insertion(context, request):
			if not context.failure.is_empty():
				return context.failure
			continue
		if not context.table["playback_id"].is_empty():
			return ""
		Progress_ScheduleRequestedTurns.run(context)
	return ""


func _try_queued_insertion(context: BattleCandidate, request: Dictionary) -> bool:
	var replacing: bool = request["kind"] == "replacement"
	var unavailable := ""
	if replacing:
		if request["fallen_unit"] not in Progress_EnterReplacement.choices(context.table):
			unavailable = "replacement_unavailable"
	else:
		unavailable = _admission.check_reservation(context.table, request)["error"]
	if not unavailable.is_empty():
		_record_rejected_insertion(context, request, unavailable)
		return false
	context.failure = _replacement.execute(context, request) if replacing else _execute_ultimate(context, request)
	return context.failure.is_empty()


func _execute_ultimate(context: BattleCandidate, request: Dictionary) -> String:
	var result := _ultimate.execute(context, request)
	if not result["error"].is_empty():
		return result["error"]
	if not result["action_id"].is_empty():
		open_playback(context, result["action_id"])
	return ""


func _record_rejected_insertion(context: BattleCandidate, request: Dictionary, reason: String) -> void:
	var kind: String = request["kind"]
	context.record(_insertion_stage(kind), kind + "_rejected", {
		"request": request, "request_id": request.get("request_id", ""), "reason": reason,
	})


func _insertion_stage(kind: String) -> String:
	return Progress_EnterReplacement.STAGE if kind == "replacement" else Progress_InsertUltimate.STAGE
