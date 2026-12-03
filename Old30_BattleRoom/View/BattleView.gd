class_name BattleView
extends Control
## @GenDomain: [30_BattleRoom][Combat][View][Rev: 18] Present combat and accept skill and reserve choices by displayed unit ID
## @GenChain: [Playback frame, published options and Godot input] -> (pack visible enemies, bind input by displayed occupant and the selected skill slot) -> [BattleIntent and sourced presentation records]
## @GenUnit: Return: Displayed frame, selected intent and playback signals | SafeOverflow: Keep the frame available on a rejected action
## @Invariant: Authority: Scene input and displayed preview | LegalPath: Resolve visible unit IDs against the published opportunity | Never: Use a displayed slot to index a different checkpoint

signal intent_requested(intent: BattleIntent, target_source: String)
signal leave_requested
signal observer_window_requested
signal playback_finished(playback_id: String)
signal playback_retry_requested
signal playback_record(record: Dictionary)

const FRAME_SIZE := Vector2(1280, 720)
const ACTION_SLOTS := ["skill_1", "skill_2", "defend"]

var _player_options := {}
var _committed_state := {}
var _opportunity: BattleWindow
var _selected_actor := ""
var _targeting := PlayerTargetSelection.new()
var _locked := true
var _message := ""
var _show_retry_button := false
var _skip_requested := false

var _cards: Array[BattleCrewCard] = []
var _ally_views: Array[BattleUnitView] = []
var _enemy_views: Array[BattleUnitView] = []
var _enemy_bodies: Array[Rect2] = []
var _enemy_meter_offsets: Array[Rect2] = []
var _actions: Array[Button] = []
@onready var _frame_root: Control = %ReferenceFrame
@onready var _status: BattleStatus = %Status
@onready var _playback: BattlePlayback = %BattlePlayback


func _ready() -> void:
	var field: Control = %FieldUnits
	for number in range(1, 5):
		_cards.append(get_node("ReferenceFrame/CrewCards/Card%d" % number) as BattleCrewCard)
		_ally_views.append(field.get_node("Ally%d" % number) as BattleUnitView)
	for number in range(1, 4):
		var view := field.get_node("Enemy%d" % number) as BattleUnitView
		_enemy_views.append(view)
		_enemy_bodies.append(view.get_rect())
		var meters := view.meters
		_enemy_meter_offsets.append(Rect2(meters.offset_left, meters.offset_top,
			meters.offset_right - meters.offset_left, meters.offset_bottom - meters.offset_top))
	_actions.assign([%Skill1, %Skill2, %Defend])
	_fit_reference_frame()
	_refresh()


func show_checkpoint(checkpoint: Dictionary, catalog: BattleCatalog) -> void:
	_playback.catalog = catalog
	_playback.show_checkpoint(checkpoint)


func play_committed(update: BattleUpdate) -> void:
	_message = ""
	_skip_requested = false
	_show_retry_button = false
	_targeting.clear_pending()
	_apply_options(update)
	%BattleHistory.append_publication(update.facts, update.state["units"])
	if update.window.kind != "playback":
		_playback.show_checkpoint(update.state)
		return
	_record_playback("playback_started", "开始演出", "%d 条已发布事实" % update.facts.size())
	_playback.start(update.previous, update.state, update.facts, update.window.playback_id)


func show_reservation(update: BattleUpdate, message: String) -> void:
	_targeting.clear_pending()
	_apply_options(update)
	show_error(message)


func show_playback_retry(message: String) -> void:
	_show_retry_button = true
	show_error(message)


func _apply_options(update: BattleUpdate) -> void:
	_opportunity = update.window
	_player_options = update.player_options
	_committed_state = update.state
	if _opportunity.kind == "action" and _opportunity.side == "ally" and _selected_actor not in _opportunity.actors:
		_selected_actor = ""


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


func _cast_input_open(slot: String) -> bool:
	return _insertion_open() if slot == "ultimate" else _input_open()


func _last_chance_open() -> bool:
	return not _locked and _opportunity != null and _opportunity.kind == "last_chance"


func _input(event: InputEvent) -> void:
	if not _cast_input_open(_targeting.slot) or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey:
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
			KEY_ESCAPE:
				if _targeting.slot.is_empty():
					return
				_cancel_targeting()
			_: return
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not _targeting.slot.is_empty():
		_cancel_targeting()
	else:
		return
	get_viewport().set_input_as_handled()


func _card_pressed(slot: int) -> void:
	if _targeting.side == "allies" or not _input_open():
		_aim_at_side("allies", slot)
		return
	var actor := _presented_id("allies", slot)
	if not _try_replacement(actor):
		_select_actor(actor)


func _try_replacement(actor: String) -> bool:
	if not (_insertion_open() or _last_chance_open()):
		return false
	if actor not in _opportunity.replacement_choices or _playback.frame["units"][actor]["hp"] > 0:
		return false
	intent_requested.emit(BattleIntent.replacement(_opportunity, actor), "")
	return true


func _ultimate_pressed(slot: int) -> void:
	var actor := _presented_id("allies", slot)
	var option := _options(actor, "ultimate")
	if option["targets"].is_empty():
		return
	if _insertion_open():
		_prepare_or_confirm(actor, "ultimate")


func _select_actor(actor: String) -> void:
	if actor not in _opportunity.actors:
		return
	if actor != _selected_actor:
		_selected_actor = actor
		_cancel_targeting()


func _aim_at_side(side: String, slot: int) -> void:
	var target := _presented_id(side, slot)
	if side == "allies" and _try_replacement(target):
		return
	if target.is_empty() or not _cast_input_open(_targeting.slot):
		return
	if _targeting.slot.is_empty() and side == "allies":
		_select_actor(target)
		return
	if side != _targeting.side or target not in _targeting.candidates:
		return
	if target == _targeting.target:
		_confirm_target()
		return
	_targeting.select(target)
	_message = ""
	_refresh()


func _presented_id(side: String, slot: int) -> String:
	var seats: Array = _playback.frame.get("enemy_seats" if side == "enemies" else "allies", [])
	return seats[slot] if slot >= 0 and slot < seats.size() else ""


func _choose_action(action_slot: String) -> void:
	if not _input_open():
		return
	_prepare_or_confirm(_selected_actor, action_slot)


func _defend_or_end_turn() -> void:
	if _last_chance_open():
		intent_requested.emit(BattleIntent.accept_defeat(_opportunity), "")
		return
	if not _input_open():
		return
	if _player_options.get(_selected_actor, {}).get("end_turn", false):
		intent_requested.emit(BattleIntent.end_turn(_opportunity, _selected_actor), "")
	else:
		_choose_action("defend")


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
	return _player_options.get(actor, {}).get(action_slot, {"targets": [], "tooltip": ""})


func _confirm_target() -> void:
	if not _cast_input_open(_targeting.slot) or _targeting.source.is_empty():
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
	%CrewCards.visible = not frame.is_empty()
	if frame.is_empty():
		_status.present(frame, "", _message)
		return
	var input_open := _input_open()
	var target_input_open := _cast_input_open(_targeting.slot)
	if target_input_open and not _targeting.side.is_empty():
		var targets: Array = _options(_targeting.actor, _targeting.slot)["targets"]
		_targeting.candidates.assign(_display_order(_targeting.side).filter(func(id): return id in targets))
	var insertion_open := _insertion_open()
	var last_chance := _last_chance_open()
	var actors: Array = _opportunity.actors if input_open else []
	var replacements: Array = _opportunity.replacement_choices if insertion_open or last_chance else []
	var aiming := _selected_actor in actors
	var active_actor := _targeting.actor if target_input_open and not _targeting.slot.is_empty() else (_selected_actor if aiming else "")
	var target := _targeting.target if target_input_open else ""
	var choosing_ally := _targeting.side == "allies"
	for slot in frame["allies"].size():
		var actor: String = frame["allies"][slot]
		var unit: Dictionary = frame["units"][actor]
		var alive: bool = unit["hp"] > 0
		var targetable := target_input_open and choosing_ally and actor in _targeting.candidates
		var can_select_actor := actor in actors and not choosing_ally
		var can_replace := not alive and actor in replacements
		var can_click := targetable or can_replace or (can_select_actor and _targeting.slot.is_empty())
		_ally_views[slot].present(unit, actor == _playback.flash, actor == target, actor == active_actor, can_click)
		var card := _cards[slot]
		var finished_turn: bool = input_open and _opportunity.kind == "action" \
			and BattleTurnState.for_actor(_committed_state, actor).get("status") == BattleTurnState.CLOSED
		card.present(unit, actor == active_actor, can_replace, finished_turn)
		var prompt: String
		if targetable:
			prompt = "确认对 %s 施放" % unit["name"] if actor == target else "选择 %s 为目标" % unit["name"]
		else:
			prompt = "选择 %s 出手" % unit["name"] if alive else "让待机角色补位"
		var ultimate := _options(actor, "ultimate")
		var can_cast: bool = not ultimate["targets"].is_empty() and _insertion_open()
		card.set_interaction(targetable or can_select_actor or can_replace, prompt,
			can_cast, ultimate.get("tooltip", "释放大招"))
	var next_enemy_round := BattleRoundState.id_for(_committed_state, int(_committed_state["round"]) + 1) if input_open else ""
	_present_enemies(frame, target, target_input_open, next_enemy_round)
	for index in ACTION_SLOTS.size():
		var action_slot: String = ACTION_SLOTS[index]
		var options := _options(_selected_actor, action_slot) if aiming else {"targets": []}
		_actions[index].disabled = options["targets"].is_empty()
		_actions[index].tooltip_text = options.get("tooltip", "")
		_actions[index].theme_type_variation = &"Targeting" if action_slot == _targeting.slot else &""
	var can_end_turn: bool = aiming and _player_options.get(_selected_actor, {}).get("end_turn", false)
	%Defend.text = "结束回合" if can_end_turn else "防御"
	%Defend.add_theme_font_size_override("font_size", 11 if can_end_turn else 13)
	if can_end_turn:
		%Defend.disabled = false
		%Defend.tooltip_text = "结束当前角色的回合"
	if last_chance:
		%Defend.disabled = false
		%Defend.text = "接受败北"
	%SkipPlayback.visible = _playback.playing or _show_retry_button
	%SkipPlayback.text = "重试回合推进" if _show_retry_button else "跳过演出"
	_status.present(frame, active_actor, _hint(frame, input_open, last_chance), _playback.caption)


func _present_enemies(frame: Dictionary, target: String, target_input_open: bool, next_enemy_round: String) -> void:
	var seats: Array = frame["enemy_seats"]
	var encounter_order: Array = frame["enemies"]
	var left := _enemy_bodies[0].position.x
	for slot in _enemy_views.size():
		var view := _enemy_views[slot]
		view.visible = slot < seats.size()
		if not view.visible:
			continue
		var enemy: String = seats[slot]
		var style_index := encounter_order.find(enemy)
		var body := _enemy_bodies[style_index]
		view.position = Vector2(left, body.position.y)
		view.size = body.size
		var offsets := _enemy_meter_offsets[style_index]
		view.meters.offset_left = offsets.position.x
		view.meters.offset_top = offsets.position.y
		view.meters.offset_right = offsets.end.x
		view.meters.offset_bottom = offsets.end.y
		if slot + 1 < seats.size():
			var gap := _enemy_bodies[slot + 1].position.x - _enemy_bodies[slot].end.x
			left += body.size.x + gap
		var unit: Dictionary = frame["units"][enemy]
		var can_click := target_input_open and _targeting.side == "enemies" and enemy in _targeting.candidates
		var next_budget := -1
		if not next_enemy_round.is_empty():
			var budget: Dictionary = _committed_state["units"][enemy].get("enemy_round_budget", {})
			if budget.get("round_id") == next_enemy_round:
				next_budget = budget["limit"]
		view.present(unit, enemy == _playback.flash, enemy == target, false, can_click, next_budget)


func _hint(frame: Dictionary, input_open: bool, last_chance: bool) -> String:
	if not _message.is_empty():
		return _message
	if _cast_input_open(_targeting.slot) and not _targeting.slot.is_empty():
		return "请选择合法目标。" if _targeting.target.is_empty() else "点击当前目标或再次按该技能确认。"
	if last_chance:
		return "首发全灭。可点阵亡站位补位，或接受败北。"
	if input_open and frame["phase"] == "player":
		return "点击角色卡选出手者，再选技能。" if _selected_actor.is_empty() else "请选择技能。"
	return ""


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
	_targeting.clear_pending()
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
