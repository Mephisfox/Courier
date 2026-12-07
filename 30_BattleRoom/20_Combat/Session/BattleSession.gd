class_name BattleSession
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Session][Rev: 18] Admit commands and publish the completed progression stop
## @GenChain: [Initial or restored table and submitted commands] -> (bind equipped counters, settle each candidate and commit) -> [Published opportunity, options and records]
## @GenUnit: Return: Publication, reservation update or identified failure | SafeOverflow: Discard failed candidate mutations
## @Invariant: Authority: Committed table, step and attempt identity | LegalPath: Publish at the boundary returned by Progression | Never: Advance from an expired window or read World saves

var _committed: Dictionary
var _catalog: BattleCatalog
var _progression: ProgressManager_Progression
var _skill_validator: SkillActionValidator
var _enemy: EnemyActionPattern
var _published_window: BattleWindow
var _attempt_serial := 0


func _init(initial_table: Dictionary, catalog: BattleCatalog) -> void:
	_committed = initial_table.duplicate(true)
	_catalog = catalog
	for unit: Dictionary in _committed.units.values():
		BattleUnitState.configure_insertion(unit, catalog.unit(unit.definition))
	_skill_validator = SkillActionValidator.new(catalog)
	var enemy_options := BattleEnemyActionOptions.new(catalog, _skill_validator)
	_enemy = EnemyActionPattern.new(enemy_options)
	_progression = ProgressManager_Progression.new(enemy_options, _enemy, _skill_validator)
	_published_window = _progression.opportunity(_committed)


func checkpoint() -> Dictionary:
	return _committed.duplicate(true)


func table_id() -> String:
	return _committed.get("table_id", "")


func step() -> int:
	return _committed.get("step", 0)


func current_opportunity() -> BattleWindow:
	return _published_window.detached()


func next_enemy_intent() -> BattleIntent:
	var choice := _enemy.preview(_committed, current_opportunity())
	return choice.get("intent")


func begin(command_id: String = "") -> BattleUpdate:
	var context := _open({"type": "begin", "command_id": command_id})
	if _committed.get("phase") != "preparation":
		return _reject(context, "战斗无法开始，或已开始")
	return _publish(context, _progression.begin(context))


func submit(intent: BattleIntent) -> BattleUpdate:
	var context := _open(intent.to_dictionary() if intent != null else {"type": "missing"})
	if intent == null:
		return _reject(context, "缺少战斗指令")
	var window := current_opportunity()
	var queued := (intent.is_insertion() and window.kind == "playback") or (intent.kind == "insertion" \
		and window.kind == "action" and window.turn_kind == BattleTurnState.INSERTED)
	var kind := "reservation" if queued else "publication"
	if not _matches_window(intent, window):
		return _reject(context, "该行动已过期", kind)
	return _publish(context, _progression.submit(context, window, intent), kind)


func complete_playback(playback_id: String, command_id: String = "") -> BattleUpdate:
	var context := _open({"type": "complete_playback", "command_id": command_id, "playback_id": playback_id})
	var window := current_opportunity()
	if playback_id.is_empty() or window.kind != "playback" or playback_id != window.playback_id:
		return _reject(context, "该演出完成信号已过期")
	return _publish(context, _progression.complete_playback(context))


func _matches_window(intent: BattleIntent, window: BattleWindow) -> bool:
	if intent.table_id != window.table_id or intent.round_id != window.round_id or intent.side != window.side:
		return false
	if intent.is_insertion() and window.kind == "playback":
		return not intent.playback_id.is_empty() and intent.playback_id == window.playback_id
	if intent.step != window.step or intent.playback_id != window.playback_id:
		return false
	if intent.kind in ["action", "end_turn"]:
		return window.turn_ids.has(intent.actor) and intent.turn_id == window.turn_ids[intent.actor]
	return intent.turn_id == window.turn_id


func _open(intent: Dictionary) -> BattleCandidate:
	_attempt_serial += 1
	var id := "%s/attempt/%d" % [table_id(), _attempt_serial]
	var command: String = intent.get("command_id", "")
	if command.is_empty():
		command = "%s/command/%d" % [table_id(), _attempt_serial]
	var context := BattleCandidate.new(_committed, _catalog, command, id)
	context.record("command_prepare", "candidate_opened", {"intent": intent.merged({"command_id": context.command_id}, true),
		"table": table_id(), "from_step": step()})
	return context


func _publish(context: BattleCandidate, stop: ProgressManager_Progression.Stop, kind: String = "publication") -> BattleUpdate:
	if not context.failure.is_empty():
		return _reject(context, context.failure, kind, "rolled_back")
	if not stop.rejected_reason.is_empty():
		return _reject(context, stop.rejected_reason, kind)
	var table := context.table
	context.seal_candidate()
	var window := stop.window
	window.step = table.step
	if window.kind != "terminal" and kind == "publication":
		context.record("turn_handoff", "window_opened", window.to_dictionary().merged({
			"phase": table["phase"], "eligible_actors": window.actors}))
	context.record("command_finish", "candidate_ready", {"phase": table["phase"],
		"status": "committed", "window_kind": window.kind})
	var update := BattleUpdate.new()
	update.kind = kind
	update.attempt_id = context.attempt_id
	update.command_id = context.command_id
	update.previous = _committed.duplicate(true)
	_committed = table
	_published_window = window
	update.state = _committed.duplicate(true)
	update.window = current_opportunity()
	update.player_options = BattlePlayerActionOptions.read(table, window, _catalog, _skill_validator)
	update.facts = context.input_record.facts
	update.trace = context.input_record.trace
	return update


func _reject(context: BattleCandidate, error: String, kind: String = "publication", status: String = "rejected") -> BattleUpdate:
	context.record("command_finish", "attempt_" + status, {"reason": error, "status": status, "from_step": step()})
	var update := BattleUpdate.new()
	update.kind = kind
	update.status = status
	update.attempt_id = context.attempt_id
	update.command_id = context.command_id
	update.error = error
	update.trace = context.input_record.trace
	return update
