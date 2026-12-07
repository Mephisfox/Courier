class_name BattleView
extends Control
## @GenDomain: [30_BattleRoom][Combat][View][Rev: 20] Select the regular or inserted action of a displayed unit by click or hold
## @GenChain: [Playback frame, published action mode and Godot input] -> (select a displayed actor, skill and legal target) -> [BattleIntent and sourced presentation records]
## @GenUnit: Return: Displayed frame, selected intent and playback signals | SafeOverflow: Keep the frame available on a rejected action
## @Invariant: Authority: Scene input and displayed preview | LegalPath: Resolve visible unit IDs against the published opportunity | Never: Use a displayed slot to index a different checkpoint

signal intent_requested(intent: BattleIntent, target_source: String)
signal leave_requested
signal observer_window_requested
signal playback_finished(playback_id: String)
signal playback_retry_requested
signal playback_record(record: Dictionary)

const FRAME_SIZE := Vector2(1280, 720)
const ACTION_SLOTS := ["skill_1", "skill_2", "defend", "ultimate"]

var _player_options := {}
var _committed_state := {}
var _opportunity: BattleWindow
var _selected_actor := ""
var _targeting := PlayerTargetSelection.new()
var _locked := true
var _message := ""
var _show_retry_button := false
var _skip_requested := false

var _ally_views: Array[BattleUnitView] = []
var _enemy_views: Array[BattleUnitView] = []
var _actions: Array[Button] = []
@onready var _frame_root: Control = %ReferenceFrame
@onready var _status: BattleStatus = %Status
@onready var _playback: BattlePlayback = %BattlePlayback


func _ready() -> void:
	var field: Control = %FieldUnits
	for number in range(1, 5):
		var view := field.get_node("Ally%d" % number) as BattleUnitView
		_ally_views.append(view)
		view.insertion_held.connect(_select_charge_turn.bind(number - 1))
	for number in range(1, 4):
		_enemy_views.append(field.get_node("Enemy%d" % number) as BattleUnitView)
	_actions.assign([%Skill1, %Skill2, %Defend, %Ultimate])
	_fit_reference_frame()
	_refresh()


func show_checkpoint(checkpoint: Dictionary, catalog: BattleCatalog) -> void:
	_playback.catalog = catalog
	_playback.show_checkpoint(checkpoint)


func play_committed(update: BattleUpdate) -> void:
	_apply_options(update)
	_targeting.clear_pending()
	_message = ""
	_skip_requested = false
	_show_retry_button = false
	%BattleHistory.append_publication(update.facts, update.state["units"], _playback.catalog)
	if update.window.kind != "playback":
		_playback.show_checkpoint(update.state)
		return
	_record_playback("playback_started", "开始演出", "%d 条已发布事实" % update.facts.size())
	_playback.start(update.previous, update.state, update.facts, update.window.playback_id)


func show_reservation(update: BattleUpdate, message: String) -> void:
	_apply_options(update)
	if not _targeting.slot.is_empty():
		var current := _options(_selected_actor, _targeting.slot)
		if _targeting.actor != _selected_actor or current.get("skill_id") != _targeting.skill_id \
				or current.targets.is_empty() or (not _targeting.target.is_empty() and _targeting.target not in current.targets):
			_targeting.clear_pending()
	show_error(message)


func show_playback_retry(message: String) -> void:
	_show_retry_button = true
	show_error(message)


func _apply_options(update: BattleUpdate) -> void:
	_opportunity = update.window
	_player_options = update.player_options
	_committed_state = update.state
	if _opportunity.kind == "action" and _opportunity.turn_kind == BattleTurnState.INSERTED:
		_selected_actor = _opportunity.actors[0]
	elif _selected_actor not in update.state["allies"] or not BattleUnitState.alive(update.state, _selected_actor):
		_selected_actor = ""


func _hold_turn(actor: String) -> String:
	if not _player_options.get(actor, {}).get("can_insert", false) or _opportunity.turn_kind == BattleTurnState.INSERTED:
		return ""
	var turn := BattleTurnState.for_actor(_committed_state, actor)
	return turn.id if turn.get("status") == BattleTurnState.OPEN else ""


func set_window_locked(locked: bool) -> void:
	_locked = locked
	_refresh()


func show_error(message: String) -> void:
	_message = message
	_refresh()


func _input_open() -> bool:
	return not _locked and _opportunity != null and _opportunity.side == "ally" \
		and _opportunity.kind == "action"


func _insertion_open() -> bool:
	if _opportunity == null or not _opportunity.allows_insertions:
		return false
	if _opportunity.kind == "playback":
		return _playback.playing
	return not _locked and _opportunity.kind == "action"


func _cast_input_open() -> bool:
	return _input_open() and _selected_actor in _opportunity.actors


func _last_chance_open() -> bool:
	return not _locked and _opportunity != null and _opportunity.kind == "last_chance"


func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if (event is InputEventKey and event.keycode == KEY_ESCAPE) or (
			event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT):
		var cancelled := not _targeting.slot.is_empty()
		for view in _ally_views:
			if view.cancel_hold():
				cancelled = true
		if cancelled:
			_cancel_targeting()
			get_viewport().set_input_as_handled()
		return
	if not _cast_input_open():
		return
	if event is InputEventKey:
		if event.keycode in [KEY_1, KEY_2, KEY_3] and _opportunity.turn_kind == BattleTurnState.INSERTED:
			return
		match event.keycode:
			KEY_1: _choose_action("skill_1")
			KEY_2: _choose_action("skill_2")
			KEY_3: _defend_or_end_turn()
			KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D:
				if _targeting.side.is_empty():
					return
				_targeting.move(-1 if event.keycode in [KEY_LEFT, KEY_A] else 1)
				_message = ""
				_refresh()
			KEY_ENTER, KEY_KP_ENTER:
				if _targeting.slot.is_empty():
					return
				_confirm_target()
			_: return
	else:
		return
	get_viewport().set_input_as_handled()


func _try_replacement(actor: String) -> bool:
	if not (_insertion_open() or _last_chance_open()):
		return false
	if actor not in _opportunity.replacement_choices or _playback.frame["units"][actor]["hp"] > 0:
		return false
	intent_requested.emit(BattleIntent.replacement(_opportunity, actor), "")
	return true


func _aim_at_side(side: String, slot: int) -> void:
	if side == "allies" and _ally_views[slot].consume_hold_release():
		return
	var occupant := _presented_id(side, slot)
	if occupant.is_empty():
		return
	if side == _targeting.side and _cast_input_open() and occupant in _targeting.candidates:
		if occupant == _targeting.target:
			_confirm_target()
		else:
			_targeting.select(occupant)
			_refresh()
		return
	if side != "allies" or _try_replacement(occupant):
		return
	if _insertion_open() and _player_options.get(occupant, {}).get("can_insert", false) and _hold_turn(occupant).is_empty():
		intent_requested.emit(BattleIntent.insertion(_opportunity, occupant), "")
		return
	if _input_open() and occupant in _opportunity.actors and _opportunity.turn_kind != BattleTurnState.INSERTED:
		_targeting.clear_pending()
		_selected_actor = occupant
		_message = ""
		_refresh()


func _select_charge_turn(slot: int) -> void:
	var actor := _presented_id("allies", slot)
	if not _insertion_open() or _hold_turn(actor).is_empty():
		return
	intent_requested.emit(BattleIntent.insertion(_opportunity, actor), "")


func _presented_id(side: String, slot: int) -> String:
	var seats: Array = _playback.frame.get("enemy_seats" if side == "enemies" else "allies", [])
	return seats[slot] if slot >= 0 and slot < seats.size() else ""


func _choose_action(action_slot: String) -> void:
	if not _cast_input_open():
		return
	_prepare_or_confirm(_selected_actor, action_slot)


func _defend_or_end_turn() -> void:
	if not _cast_input_open():
		return
	if _player_options[_selected_actor].get("end_turn", false):
		intent_requested.emit(BattleIntent.end_turn(_opportunity, _selected_actor), "")
	else:
		_choose_action("defend")


func _accept_defeat() -> void:
	if _last_chance_open():
		intent_requested.emit(BattleIntent.accept_defeat(_opportunity), "")


func _prepare_or_confirm(actor: String, action_slot: String) -> void:
	if actor == _targeting.actor and action_slot == _targeting.slot:
		_confirm_target()
		return
	var options := _options(actor, action_slot)
	if options["targets"].is_empty():
		return
	if _prepare_target(actor, action_slot, options) and _targeting.side.is_empty():
		_confirm_target()


func _prepare_target(actor: String, slot: String, option: Dictionary) -> bool:
	var target_mode: BattleSkill.Target = option["target_mode"]
	var targets: Array = option["targets"]
	var leftmost_ally := ""
	var ordered_targets := targets
	match target_mode:
		BattleSkill.Target.OPPONENT:
			ordered_targets = _display_order("enemies").filter(func(id): return id in targets)
		BattleSkill.Target.ALLY, BattleSkill.Target.OTHER_ALLY:
			var allies := _display_order("allies")
			leftmost_ally = allies[0] if not allies.is_empty() else ""
			ordered_targets = allies.filter(func(id): return id in targets)
	if ordered_targets.is_empty():
		return false
	_targeting.prepare(actor, slot, option["skill_id"], target_mode, ordered_targets, leftmost_ally)
	_message = ""
	_refresh()
	return true


func _display_order(side: String) -> Array:
	var frame := _playback.frame
	if side == "enemies":
		return frame["enemy_seats"]
	# The four numbered ally controls run right to left in the scene.
	var allies: Array = frame["allies"].duplicate()
	allies.reverse()
	return allies.filter(func(id): return BattleUnitState.alive(frame, id))


func _options(actor: String, action_slot: String) -> Dictionary:
	var slots: Dictionary = _player_options.get(actor, {})
	return slots.get(action_slot, {"targets": [], "tooltip": ""})


func _confirm_target() -> void:
	if not _cast_input_open() or _targeting.source.is_empty():
		return
	var options := _options(_targeting.actor, _targeting.slot)
	if options["targets"].is_empty():
		_targeting.clear_pending()
		show_error("该行动当前不可用。")
		return
	if _targeting.target not in _targeting.candidates:
		_prepare_target(_targeting.actor, _targeting.slot, options)
		return
	var intent := _targeting.confirm(_opportunity, options["targets"])
	if intent == null:
		_prepare_target(_targeting.actor, _targeting.slot, options)
		return
	intent_requested.emit(intent, _targeting.source)


func _cancel_targeting() -> void:
	_targeting.clear_pending()
	_message = ""
	_refresh()


func _refresh() -> void:
	var frame: Dictionary = _playback.frame
	%FieldUnits.visible = not frame.is_empty()
	%ShotControls.visible = not frame.is_empty() and _cast_input_open()
	%AcceptDefeat.visible = _last_chance_open()
	if frame.is_empty():
		%ActorName.hide()
		%TargetName.hide()
		_status.present(frame, _message)
		return
	var targeting := not _targeting.slot.is_empty() and _cast_input_open()
	if targeting and not _targeting.side.is_empty():
		var legal: Array = _options(_targeting.actor, _targeting.slot)["targets"]
		_targeting.candidates.assign(_display_order(_targeting.side).filter(func(id): return id in legal))
	var actor := _selected_actor
	var target := ""
	if targeting:
		actor = _targeting.actor
		target = _targeting.target
	elif _playback.playing:
		actor = _playback.action_actor
		target = _playback.action_target
	%ActorName.text = frame.units.get(actor, {}).get("name", "")
	%TargetName.text = frame.units.get(target, {}).get("name", "")
	%ActorName.visible = not %ActorName.text.is_empty()
	%TargetName.visible = not %TargetName.text.is_empty()
	_present_allies(frame, actor, target, targeting)
	_present_enemies(frame, actor, target, targeting)
	_present_actions(targeting)
	%SkipPlayback.visible = _playback.playing or _show_retry_button
	%SkipPlayback.text = "重试回合推进" if _show_retry_button else "跳过演出"
	var hint := _message
	if hint.is_empty() and _last_chance_open():
		hint = "首发全灭。点击阵亡角色补位，或接受败北。"
	elif hint.is_empty() and targeting:
		hint = "请选择合法目标。" if target.is_empty() else "点击当前目标确认，或点击其他目标改选。"
	elif hint.is_empty() and not _hold_turn(_selected_actor).is_empty():
		hint = "长按角色可插入出手。"
	_status.present(frame, hint, _playback.caption if _playback.playing else "")


func _present_allies(frame: Dictionary, displayed_actor: String, target: String, targeting: bool) -> void:
	var replacements: Array = _opportunity.replacement_choices if _insertion_open() or _last_chance_open() else []
	for slot in frame["allies"].size():
		var actor: String = frame["allies"][slot]
		var unit: Dictionary = frame["units"][actor]
		var replaceable := actor in replacements and int(unit["hp"]) == 0
		var can_click := replaceable or int(unit["hp"]) > 0
		var targetable := targeting and _targeting.side == "allies" and actor in _targeting.candidates
		if targeting and _targeting.side == "allies":
			can_click = targetable or replaceable or _player_options.get(actor, {}).get("can_insert", false)
		var active := actor == displayed_actor
		var hold_turn := _hold_turn(actor) if can_click and not targetable else ""
		_ally_views[slot].present(unit, actor == _playback.flash, actor == target, active, can_click, hold_turn)
		if replaceable:
			_ally_views[slot].tooltip_text += "\n点击让待机角色补位"
		elif not hold_turn.is_empty():
			_ally_views[slot].tooltip_text += "\n长按角色可插入出手"


func _present_enemies(frame: Dictionary, displayed_actor: String, target: String, targeting: bool) -> void:
	var seats: Array = frame["enemy_seats"]
	for slot in _enemy_views.size():
		var view := _enemy_views[slot]
		view.visible = slot < seats.size()
		if view.visible:
			var enemy: String = seats[slot]
			var can_target := targeting and _targeting.side == "enemies" and enemy in _targeting.candidates
			view.present(frame["units"][enemy], enemy == _playback.flash, enemy == target,
				enemy == displayed_actor, can_target)
			if _input_open():
				var budget: Dictionary = _committed_state["units"][enemy].get("enemy_round_budget", {})
				if budget.get("round_id") == BattleRoundState.id_for(_committed_state, int(_committed_state["round"]) + 1):
					view.tooltip_text += "\n下轮耗精上限 %d" % budget["limit"]


func _present_actions(targeting: bool) -> void:
	%InsertionCost.visible = _cast_input_open() and _opportunity.turn_kind == BattleTurnState.INSERTED
	for index in ACTION_SLOTS.size():
		var slot: String = ACTION_SLOTS[index]
		var option := _options(_selected_actor, slot)
		var button := _actions[index]
		button.visible = option.has("skill_id")
		button.disabled = not _cast_input_open() or option["targets"].is_empty()
		button.tooltip_text = option["tooltip"]
		button.theme_type_variation = &"Targeting" if targeting and slot == _targeting.slot else &""
	var can_end_turn: bool = _cast_input_open() and _player_options[_selected_actor].get("end_turn", false)
	%Defend.text = "E" if can_end_turn else "D"
	if can_end_turn:
		%Defend.disabled = false
		%Defend.tooltip_text = "End Turn（结束当前角色的回合）"


func _skip_playback() -> void:
	if _show_retry_button:
		playback_retry_requested.emit()
		return
	if not _playback.playing:
		return
	_skip_requested = true
	_record_playback("playback_skipped", "跳过演出", "直接显示本次已发布的最终状态")
	_playback.skip()


func _on_playback_completed(playback_id: String) -> void:
	if _opportunity == null or playback_id != _opportunity.playback_id:
		return
	var detail := "已显示最终状态（跳过余下演出）" if _skip_requested else "已显示最终状态"
	_record_playback("playback_finished", "演出结束", detail)
	playback_finished.emit(playback_id)


func _on_fact_revealed(fact: Dictionary, caption: String) -> void:
	var kind := String(fact["kind"])
	var title := "显示敌方靠拢" if kind == "formation_changed" else "播放 %s" % kind
	_record_playback(kind, title, caption, int(fact.get("fact_sequence", 0)))


func _record_playback(kind: String, title: String, detail: String, fact_sequence := 0) -> void:
	var record := {
		"kind": kind, "title": title, "detail": detail, "point": "playback",
		"playback_id": _opportunity.playback_id,
	}
	if fact_sequence > 0:
		record["fact_sequence"] = fact_sequence
	playback_record.emit(record)


func _leave() -> void:
	leave_requested.emit()


func _open_observer_window() -> void:
	observer_window_requested.emit()


func _fit_reference_frame() -> void:
	if not is_node_ready():
		return
	var zoom := minf(size.x / FRAME_SIZE.x, size.y / FRAME_SIZE.y)
	_frame_root.scale = Vector2.ONE * zoom
	_frame_root.position = (size - FRAME_SIZE * zoom) * 0.5
