class_name BattleRoom
extends Control
## @GenDomain: [30_BattleRoom][Combat][Composition][Rev: 12] Present session publications, accept player input and route regular enemy decisions
## @GenChain: [Prepared entry, submitted intents and completed presentation windows] -> (report the confirmed primary target, publish results and route legal input) -> [Player control, enemy control or terminal delivery]
## @GenUnit: Return: Playable battle and terminal handoff | SafeOverflow: Keep the terminal panel available for delivery retry
## @Invariant: Authority: Scene handoff, pending playback receipt and retry | LegalPath: Present the published update before routing its opportunity | Never: Derive the next side from a decision source's output

signal command_resolved(command: Dictionary, result: Dictionary)
signal records_observed(records: Array)

@onready var _view: BattleView = %BattleView
@onready var _result_panel: BattleResultPanel = %ResultPanel
@export var observer_window_enabled := true
var _observer_window: ObserverWindow

var _entry: BattleEntry
var _session: BattleSession
var _delivery: BattleResultDelivery
var _map_scene: String
var _leaving := false
var _pending_playback: BattleUpdate
var _awaiting_playback_retry := false
var _terminal_command_id := ""
var _command_serial := 0


func prepare_entry(entry: BattleEntry, commit_result: Callable, map_scene: String) -> String:
	if entry == null or entry.initial.is_empty() or _session != null or not commit_result.is_valid() or map_scene.is_empty():
		return "战斗交接配置不完整。"
	_entry = entry
	_delivery = BattleResultDelivery.new(entry.location_id, commit_result)
	_map_scene = map_scene
	_session = BattleSession.new(entry.initial, entry.catalog)
	return ""


func _ready() -> void:
	if observer_window_enabled:
		_observer_window = preload("res://30_BattleRoom/View/ObserverWindow/ObserverWindow.tscn").instantiate()
		add_child(_observer_window)
		command_resolved.connect(_observer_window.add_update)
		records_observed.connect(_observer_window.add_records)
	else:
		_view.get_node("%ObserverWindow").hide()
	_view.set_window_locked(true)
	if _session == null:
		_view.show_error("请从地图进入战斗。")
		return
	_log("entry", "communication", "地图交付遭遇和档案快照", {
		"关卡": _entry.location_id, "遭遇": _entry.catalog.encounter.id,
		"编队": _entry.party, "局外修正": _entry.modifiers,
	})
	var initial := _session.checkpoint()
	_log("entry", "logic", "本场装入的定义与开局 Power 配置", BattleCatalogReport.describe(_entry.catalog), "loaded_configuration")
	_log("entry", "logic", "建立开局台面", {
		"台面": _session.table_id(), "首发": initial["allies"], "待机": initial["reserve"],
		"敌方": initial["enemies"], "单位": initial["units"],
	})
	_view.show_checkpoint(initial, _entry.catalog)
	_begin.call_deferred()


func _begin() -> void:
	if _leaving:
		return
	_log("entry", "communication", "场景就绪，启动第一回合")
	var command := {"type": "begin", "table_id": _session.table_id(), "step": _session.step(), "command_id": _next_command_id()}
	_finish_command(command, _session.begin(command["command_id"]))


func _intent_requested(intent: BattleIntent, target_source: String) -> void:
	_submit(intent, target_source)


func _record_target_confirmation(command: Dictionary, target_source: String, attempt_id: String) -> void:
	var state := _session.checkpoint()
	var units: Dictionary = state["units"]
	var actor: String = command["actor"]
	var skill_id: String = command["skill"]
	var target: String = command["selected_target"]
	var skill := _entry.catalog.skill(skill_id)
	_observe({
		"phase": "combat", "round_id": command["round_id"], "step": command["step"],
		"turn_id": command["turn_id"], "playback_id": command["playback_id"],
		"command_id": command["command_id"], "attempt_id": attempt_id, "actor": actor,
		"channel": "interaction", "point": "target_confirmation", "title": "确认目标",
		"detail": {
			"施放者": units.get(actor, {}).get("name", actor), "技能": skill.display_name if skill != null else skill_id,
			"选招目标": units.get(target, {}).get("name", target), "来源": target_source,
			"actor": actor, "skill": skill_id, "selected_target": target,
		},
	})


func _can_submit(insertion := false) -> bool:
	return _session != null and not _leaving and _delivery.result == null \
		and (_pending_playback == null or insertion)


func _submit(intent: BattleIntent, target_source: String = "") -> bool:
	if intent == null or not _can_submit(intent.is_insertion()):
		return false
	intent.command_id = _next_command_id()
	var command := intent.to_dictionary()
	var update := _session.submit(intent)
	if not target_source.is_empty() and command["type"] in ["shot", "ultimate"]:
		_record_target_confirmation(command, target_source, update.attempt_id)
	_finish_command(command, update)
	return update.error.is_empty()


func _next_command_id() -> String:
	_command_serial += 1
	return "%s/command/%d" % [_session.table_id(), _command_serial]


func _finish_command(command: Dictionary, publication: BattleUpdate) -> void:
	if command_resolved.has_connections():
		command_resolved.emit(command.duplicate(true), publication.to_dictionary())
	if not publication.error.is_empty():
		_observe({
			"phase": "combat", "round_id": command.get("round_id", ""), "step": command["step"],
			"turn_id": command.get("turn_id", ""), "playback_id": command.get("playback_id", ""),
			"command_id": command["command_id"], "attempt_id": publication.attempt_id,
			"channel": "communication", "point": "command_rejection", "title": "指令被拒绝",
			"detail": {"accepted": false, "error": publication.error},
		})
		_view.show_error(publication.error)
		return
	var window := publication.window
	if publication.kind == "reservation":
		_view.show_reservation(publication, "补位已预约。" if command["type"] == "replace" else "大招已预约。")
		return
	_awaiting_playback_retry = false
	_pending_playback = publication if window.kind == "playback" else null
	_view.set_window_locked(window.kind not in ["action", "last_chance"])
	_observe({
		"phase": "combat", "round_id": window.round_id, "step": window.step, "turn_id": window.turn_id,
		"attempt_id": publication.attempt_id, "playback_id": window.playback_id, "command_id": command["command_id"],
		"channel": "communication", "point": "publication", "title": "发布已提交台面",
		"detail": {"台面": window.table_id, "步号": window.step, "事实数": publication.facts.size(),
			"下一窗口": window.kind, "阵营": window.side, "accepted": true},
	})
	_view.play_committed(publication)
	if window.kind == "terminal":
		_terminal_command_id = command["command_id"]
		_finish(String(publication.state["winner"]))
	elif window.kind == "action" and window.side == "enemy":
		_run_enemy.call_deferred(window)


func _playback_record(record: Dictionary) -> void:
	if _pending_playback == null or record["playback_id"] != _pending_playback.window.playback_id:
		return
	record["attempt_id"] = _pending_playback.attempt_id
	record["phase"] = "combat"
	record["channel"] = "animation"
	_observe(record)


func _playback_finished(playback_id: String) -> void:
	if _awaiting_playback_retry or _pending_playback == null or _pending_playback.window.playback_id != playback_id:
		return
	_complete_pending_playback()


func _retry_playback() -> void:
	if _awaiting_playback_retry:
		_complete_pending_playback()


func _complete_pending_playback() -> void:
	if _leaving or _pending_playback == null:
		return
	var playback_id := _pending_playback.window.playback_id
	var current := _session.current_opportunity()
	if current.kind != "playback" or current.playback_id != playback_id:
		return
	var command := {"type": "complete_playback", "table_id": current.table_id, "step": current.step,
		"round_id": current.round_id, "turn_id": current.turn_id, "playback_id": playback_id,
		"command_id": _next_command_id()}
	var publication := _session.complete_playback(playback_id, command["command_id"])
	_awaiting_playback_retry = not publication.error.is_empty()
	_finish_command(command, publication)
	if _awaiting_playback_retry:
		_view.show_playback_retry(publication.error)


func _run_enemy(expected: BattleWindow) -> void:
	await get_tree().create_timer(0.30).timeout
	if not is_inside_tree() or not _can_submit():
		return
	var current := _session.current_opportunity()
	if current.table_id != expected.table_id or current.step != expected.step or current.turn_id != expected.turn_id:
		return
	var intent := _session.next_enemy_intent()
	if intent != null:
		_submit(intent)


func _observer_window_requested() -> void:
	if is_instance_valid(_observer_window):
		_observer_window.open()


func _finish(winner: String) -> void:
	_delivery.prepare(winner)
	var result := _delivery.result
	_result_panel.show_result(winner)
	_log("exit", "logic", "形成战斗结果", {
		"关卡": result.location_id, "胜方": winner, "通关变化": result.cleared_location(),
	}, "result")
	_save_result()


func _save_result() -> void:
	_log("exit", "communication", "将结果交回 World", _delivery.result.location_id, "result")
	_delivery.submit()
	_result_panel.show_delivery(_delivery.feedback, _delivery.accepted)
	_log("exit", "communication", "World 已接受结果" if _delivery.accepted else "World 保存失败", _delivery.feedback, "result")


func _result_button_pressed() -> void:
	if _leaving or _delivery.result == null:
		return
	if _delivery.accepted:
		_leave_requested()
	else:
		_save_result()


func _leave_requested() -> void:
	if _leaving or _session == null or (_delivery.result != null and not _delivery.accepted):
		return
	if _pending_playback != null and not String(_pending_playback.state.get("winner", "")).is_empty():
		_view.show_error("终局演出结束后可返回地图。")
		return
	_leaving = true
	if _delivery.result == null:
		_log("exit", "logic", "放弃本次台面，保留局外状态")
	_log("exit", "communication", "请求返回地图", _map_scene)
	var error := get_tree().change_scene_to_file(_map_scene)
	if error != OK:
		_leaving = false
		var message := "无法返回地图（%s）。" % error_string(error)
		_view.show_error(message)
		if _delivery.result != null:
			_result_panel.show_delivery(message, _delivery.accepted)


func _log(phase: String, channel: String, title: String, detail: Variant = "", point: String = "") -> void:
	var record := {"phase": phase, "channel": channel, "title": title, "detail": detail, "point": point}
	if point == "result":
		record["command_id"] = _terminal_command_id
	_observe(record)


func _observe(record: Dictionary) -> void:
	records_observed.emit([record])
