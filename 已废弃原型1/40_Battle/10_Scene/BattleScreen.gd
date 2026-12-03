extends Control
## @GenDomain: [40_Battle][Combat][View][Rev: 2] BattleScreen presents free actor selection, aim and the committed shot
## @GenChain: [Player or session intent] -> (submit, reveal and open the next window) -> [Displayed table and input controls]
## @GenUnit: Return: A prepared page and interactive projection | SafeOverflow: Show a retry and keep the previous frame
## @Invariant: Authority: Aim selection and playback pacing | LegalPath: Send intents through BattleSession and present its committed result | Never: Determine the next actor from a card position or animation

const Session := preload("res://40_Battle/BattleSession.gd")
const BattleState := preload("res://40_Battle/20_State/BattleState.gd")
const Playback := preload("res://40_Battle/40_Playback/ShotPlayback.gd")
const TableCanvas := preload("res://40_Battle/10_Scene/TableCanvas.gd")
const SkillDef := preload("res://100_Content/skill_def.gd")

@export var action_radii := Vector3(42, 26, 23)

var game: Node
var session: Session
var playback: Playback
var selected_actor := ""
var selected_target := ""
var selected_slot := ""

var _canvas: TableCanvas
var _committing := false
var _leaving := false
var _play_generation := 0
var _settled_generation := 0
var _enemy_step := -1
var _message := ""
var _failed_intent := {}
var _actions := {}
var _cards: Array[Button] = []
var _ultimates: Array[Button] = []
var _ally_targets: Array[Button] = []
var _enemy_targets: Array[Button] = []
var _enemy_meters: Array[Control] = []
var _skip: Button
var _skip_replacement: Button
var _retry: Button
var _leave: Button


func prepare_battle(root: Node, checkpoint: Dictionary, write_checkpoint: Callable) -> bool:
	if not BattleState.is_valid(checkpoint) or not _bind_layout():
		return false
	game = root
	session = Session.new(checkpoint, write_checkpoint)
	return true


func _ready() -> void:
	if session == null:
		return
	_sync_layout()
	playback.show_checkpoint(session.checkpoint())
	_drive_window.call_deferred()


func _input_open() -> bool:
	return session != null and not _committing and not _leaving and not playback.playing


func _is_current_view() -> bool:
	return is_inside_tree() and self == game.current_page


func _aim_at_side(side: String, slot: int) -> void:
	if not _input_open() or selected_actor.is_empty():
		return
	var seats: Array = playback.frame[side]
	var id: String = seats[slot]
	if int(playback.frame["units"][id]["hp"]) <= 0:
		return
	selected_target = id
	_message = ""
	if selected_slot.is_empty():
		_refresh()
	else:
		await _choose_action(selected_slot)


func _select_actor(id: String) -> void:
	if id != selected_actor:
		selected_actor = id
		selected_target = ""
		selected_slot = ""
	_message = ""


func _card_pressed(slot: int) -> void:
	if not _input_open():
		return
	var id: String = playback.frame["allies"][slot]
	if id in session.replacement_choices():
		await submit(session.replacement_intent(id))
	elif id in session.eligible_actors():
		_select_actor(id)
		_refresh()


func _ultimate_pressed(slot: int) -> void:
	if not _input_open():
		return
	var id: String = playback.frame["allies"][slot]
	if _targets(id, "ultimate").is_empty():
		return
	_select_actor(id)
	await _choose_action("ultimate")


func _targets(actor: String, slot: String) -> Array:
	var skill := session.skill_for(actor, slot)
	return [] if skill == null else session.targets_for(actor, skill.id)


func _choose_action(slot: String) -> void:
	if not _input_open():
		return
	var skill := session.skill_for(selected_actor, slot)
	if skill == null:
		return
	var targets := session.targets_for(selected_actor, skill.id)
	if targets.is_empty():
		return
	if skill.target in [SkillDef.Target.SELF, SkillDef.Target.ALL_OPPONENTS]:
		await submit(session.shot_intent(selected_actor, skill.id, targets[0]))
	elif selected_target in targets:
		await submit(session.shot_intent(selected_actor, skill.id, selected_target))
	else:
		selected_slot = slot
		selected_target = ""
		_message = "请选择目标"
		_refresh()


func submit(intent: Dictionary) -> bool:
	if not _input_open() or not _is_current_view() or intent.is_empty():
		return false
	_committing = true
	_failed_intent = {}
	_message = ""
	_refresh()
	var result := await session.submit(intent)
	if not _is_current_view():
		return false
	_committing = false
	if result.has("error"):
		_message = result["error"]
		if result.get("retry", false):
			_failed_intent = intent.duplicate()
		_refresh()
		return false
	selected_slot = ""
	selected_target = ""
	if selected_actor not in session.eligible_actors():
		selected_actor = ""
	_play_generation += 1
	playback.start(result["previous"], result["state"], result["facts"], _play_generation)
	return true


func _on_shot_playback_completed(table_id: String, generation: int) -> void:
	_on_playback_completed(table_id, generation, get_instance_id())


func _on_playback_completed(table_id: String, generation: int, view_id: int) -> void:
	if view_id != get_instance_id() or not _is_current_view() or _leaving:
		return
	if playback.playing or table_id != session.table_id() or generation != _play_generation or generation <= _settled_generation:
		return
	_settled_generation = generation
	_drive_window()


func _drive_window() -> void:
	if not _is_current_view() or not _input_open():
		return
	var intent := session.next_enemy_intent()
	if intent.is_empty() or _enemy_step == intent["step"]:
		return
	_enemy_step = intent["step"]
	await get_tree().create_timer(0.35).timeout
	if not _is_current_view():
		return
	_enemy_step = -1
	if _input_open() and intent["table_id"] == session.table_id() and intent["step"] == session.step():
		await submit(intent)


func _return_to_lobby() -> void:
	if _committing or _leaving:
		return
	_leaving = true
	_refresh()
	if not await game.go("lobby") and is_inside_tree():
		_leaving = false
		_refresh()
		_drive_window()


func _decline_replacement() -> void:
	await submit(session.replacement_intent())


func _retry_shot() -> void:
	await submit(_failed_intent)


func _skip_playback() -> void:
	playback.skip()


func _refresh() -> void:
	var frame := playback.frame
	var open := _input_open()
	var actors := session.eligible_actors() if open else []
	var replacements := session.replacement_choices() if open else []
	var targets := _targets(selected_actor, selected_slot) if selected_actor in actors and not selected_slot.is_empty() else []
	for slot in range(4):
		var id: String = frame["allies"][slot]
		var unit: Dictionary = frame["units"][id]
		var alive := int(unit["hp"]) > 0
		_ally_targets[slot].disabled = selected_actor not in actors or not alive or (not selected_slot.is_empty() and id not in targets)
		_ally_targets[slot].tooltip_text = unit["name"]
		_cards[slot].disabled = id not in actors and id not in replacements
		_cards[slot].tooltip_text = "选择 %s 出手" % unit["name"] if alive else "让待机角色补位"
		_ultimates[slot].visible = id in actors and not _targets(id, "ultimate").is_empty()
	for slot in range(_enemy_targets.size()):
		var id: String = frame["enemies"][slot]
		var unit: Dictionary = frame["units"][id]
		_enemy_targets[slot].disabled = selected_actor not in actors or int(unit["hp"]) <= 0 or (not selected_slot.is_empty() and id not in targets)
		_enemy_targets[slot].tooltip_text = unit["name"]
	for slot: String in _actions:
		var skill := session.skill_for(selected_actor, slot)
		_actions[slot].disabled = selected_actor not in actors or _targets(selected_actor, slot).is_empty()
		_actions[slot].tooltip_text = skill.tooltip() if skill != null else ""
		_canvas.action_available[slot] = not _actions[slot].disabled
	_skip.visible = playback.playing and not _leaving
	_skip_replacement.visible = open and not frame["offer"].is_empty()
	var surviving: Array = frame["allies"].filter(func(id): return int(frame["units"][id]["hp"]) > 0)
	_skip_replacement.text = "放弃战斗" if surviving.is_empty() else "暂不补位"
	_leave.disabled = _committing or _leaving
	_retry.visible = open and not _failed_intent.is_empty()
	_canvas.frame = frame
	_canvas.aim = selected_target if open else ""
	_canvas.selected_actor = selected_actor if open else ""
	_canvas.flash = playback.flash
	_canvas.caption = playback.caption
	_canvas.hint = _hint(open, not surviving.is_empty())
	_canvas.selected_action = selected_slot
	_canvas.queue_redraw()


func _hint(open: bool, has_frontliner: bool) -> String:
	if _committing:
		return "正在保存这一杆…"
	if not _message.is_empty():
		return _message
	if not open:
		return ""
	var frame := playback.frame
	if not frame["offer"].is_empty():
		return "点击阵亡者的头像补位，也可暂时留空" if has_frontliner else "四名首发已阵亡。选择一个头像补位，或放弃本局。"
	if frame["phase"] == "finished":
		return "可返回大厅"
	if frame["phase"] == "player":
		if frame["step"] == 0 and not String(frame["opening_target"]).is_empty():
			var marked: String = frame["units"][frame["opening_target"]]["name"]
			return "首领将两连击攻击%s。可先选盾位，为该队友设置援护。" % marked
		return "点击角色卡选出手者，再选技能和目标。" if selected_actor.is_empty() else ""
	return ""


func _bind_layout() -> bool:
	_canvas = get_node_or_null("TableCanvas") as TableCanvas
	playback = get_node_or_null("ShotPlayback") as Playback
	_leave = get_node_or_null("TableControls/ReturnToLobby") as Button
	_skip = get_node_or_null("TableControls/SkipPlayback") as Button
	_retry = get_node_or_null("TableControls/RetryShot") as Button
	_skip_replacement = get_node_or_null("TableControls/SkipReplacement") as Button
	_actions = {
		"skill_1": get_node_or_null("ShotControls/Skill1") as Button,
		"skill_2": get_node_or_null("ShotControls/Skill2") as Button,
		"defend": get_node_or_null("ShotControls/Defend") as Button,
	}
	for seat in range(1, 5):
		var card := "CrewCards/Card%d" % seat
		_ally_targets.append(get_node_or_null("AimZones/Ally%d" % seat) as Button)
		_cards.append(get_node_or_null(card) as Button)
		_ultimates.append(get_node_or_null("%s/Ultimate%d" % [card, seat]) as Button)
	for seat in range(1, 4):
		_enemy_targets.append(get_node_or_null("AimZones/Enemy%d" % seat) as Button)
		_enemy_meters.append(get_node_or_null("EnemyMeters/EnemyMeter%d" % seat) as Control)
	return not [_canvas, playback, _leave, _skip, _retry, _skip_replacement].has(null) \
		and not _actions.values().has(null) and not _cards.has(null) and not _ultimates.has(null) \
		and not _ally_targets.has(null) and not _enemy_targets.has(null) and not _enemy_meters.has(null)


func _sync_layout() -> void:
	var action_buttons: Array[Button] = []
	for index in range(TableCanvas.ACTIONS.size()):
		var button: Button = _actions[TableCanvas.ACTIONS[index]]
		var center := button.get_rect().get_center()
		var extent := Vector2.ONE * action_radii[index]
		button.position = center - extent
		button.size = extent * 2
		action_buttons.append(button)
	_canvas.ally_rects = _canvas_rects(_ally_targets)
	_canvas.card_rects = _canvas_rects(_cards)
	_canvas.enemy_rects = _canvas_rects(_enemy_targets)
	_canvas.enemy_meter_rects = _canvas_rects(_enemy_meters)
	_canvas.action_rects = _canvas_rects(action_buttons)


func _canvas_rects(controls: Array) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var canvas_from_global := _canvas.get_global_transform().affine_inverse()
	for control: Control in controls:
		rects.append(canvas_from_global * control.get_global_rect())
	return rects
