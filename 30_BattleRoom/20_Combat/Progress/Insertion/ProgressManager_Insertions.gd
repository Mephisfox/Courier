class_name ProgressManager_Insertions
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Insertion][Rev: 6] Admit independent Turns and service their requests in arrival order
## @GenChain: [Player entry, ready counter or playback receipt] -> (queue, enter and finish one Turn) -> [Next request or resumed regular Turn]
## @GenUnit: Return: Entry or action rejection, or a candidate ready to advance
## @Invariant: Authority: Insertion handoff | LegalPath: Finish the current inserted Turn before taking the next request

const STAGE := "turn_handoff"

var _skill_turn: Progress_InsertedTurn
var _replacement := Progress_EnterReplacement.new()


func _init(admission: Progress_AdmitSkillAction) -> void:
	_skill_turn = Progress_InsertedTurn.new(admission)


func request_skill_turn(context: BattleCandidate, intent: BattleIntent) -> String:
	if intent.decision_source != "player" or not BattleInsertionState.can_request_charge_turn(context.table, intent.actor):
		return "当前输入不能为该角色预约插入回合"
	var request := {"kind": "insertion", "actor": intent.actor, "request_id": context.insertion_id("insertion"),
		"source_round_id": intent.round_id, "source_turn_id": intent.turn_id, "source_playback_id": intent.playback_id}
	_enqueue(context, request)
	return ""


func enqueue_ready_counters(context: BattleCandidate) -> void:
	var table := context.table
	if BattleFormation.living(table, "ally").is_empty() or BattleFormation.living(table, "enemy").is_empty():
		return
	var ready: Array[Dictionary] = []
	for unit: Dictionary in table.units.values():
		var counter: Dictionary = unit.get("ultimate_counter", {})
		if counter.get("remaining", -1) == 0 and not counter.get("ready_source", {}).is_empty() \
				and BattleFormation.seated(table, unit.id) and BattleUnitState.alive(table, unit.id) \
				and not BattleInsertionState.insertion_reserved(table, "insertion", unit.id):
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
		var request := {"kind": "insertion", "actor": unit.id, "request_id": context.insertion_id("insertion"),
			"counter_source": unit.ultimate_counter.ready_source.duplicate(true)}
		_enqueue(context, request)


func request_replacement(context: BattleCandidate, fallen_unit: String) -> String:
	if fallen_unit not in Progress_EnterReplacement.choices(context.table):
		return "该站位不能补位"
	var request := {"kind": "replacement", "fallen_unit": fallen_unit, "request_id": context.insertion_id("replacement")}
	if context.table.playback_id.is_empty():
		return _replacement.execute(context, request)
	_enqueue(context, request)
	return ""


func _enqueue(context: BattleCandidate, request: Dictionary) -> void:
	var table := context.table
	BattleInsertionState.reserve(table, request)
	var stage := Progress_EnterReplacement.STAGE if request.kind == "replacement" else Progress_InsertedTurn.STAGE
	context.record(stage, request.kind + "_reserved", {"request": request, "request_id": request.request_id,
		"playback_id": table.playback_id, "turn_id": BattleTurnState.turn_id(table)})


func enter_next(context: BattleCandidate) -> void:
	var request: Dictionary = context.table.insertion_requests.pop_front()
	if request.kind == "replacement":
		if request.fallen_unit in Progress_EnterReplacement.choices(context.table):
			context.failure = _replacement.execute(context, request)
		else:
			context.record(Progress_EnterReplacement.STAGE, "replacement_rejected", {
				"request": request, "request_id": request.request_id, "reason": "replacement_unavailable"})
		return
	var error := _skill_turn.entry_error(context, request)
	context.record(Progress_InsertedTurn.STAGE, "insertion_checked", {"request": request,
		"request_id": request.request_id, "accepted": error.is_empty(), "reason": error})
	if not error.is_empty():
		context.record(Progress_InsertedTurn.STAGE, "insertion_rejected", {"request": request,
			"request_id": request.request_id, "reason": error})
		return
	_skill_turn.enter(context, request)


func choose(context: BattleCandidate, intent: BattleIntent) -> String:
	return _skill_turn.choose(context, intent)


static func open_playback(context: BattleCandidate, action_id: String) -> void:
	BattleInsertionState.open_playback(context.table, action_id)
	context.record(STAGE, "playback_opened", {"playback_id": context.table.playback_id})


func complete_playback(context: BattleCandidate) -> void:
	var table := context.table
	var playback_id: String = table.playback_id
	table.playback_id = ""
	context.record(STAGE, "playback_consumed", {"playback_id": playback_id})
	var turn := BattleTurnState.active(table)
	if turn.get("kind") == BattleTurnState.INSERTED:
		_skill_turn.finish(context, turn.id)


func advance_open_turn(context: BattleCandidate) -> bool:
	return _skill_turn.advance_open(context)
