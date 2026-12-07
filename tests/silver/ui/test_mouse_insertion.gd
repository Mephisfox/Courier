extends GutTest
## @TestTier: silver
## @TestBasis: 插入回合入场与选招修复方案.md#验收、敌我U主动施放治理方案.md#验收

const DEFAULTS := preload("res://10_Content/NewGame/defaults.tres")
const MEDIC := "a:medic"
const BREAKER := "a:breaker"
const GUARD := "a:guard"
const INSERTED_MARKER := preload("res://10_Content/Battle/Powers/inserted_turn.tres")

var _command: Dictionary
var _update: Dictionary
var _insertion_commands := 0


func _record(command: Dictionary, update: Dictionary) -> void:
	_command = command
	_update = update
	if command.type == "insertion":
		_insertion_commands += 1


func _point(button: Control) -> Vector2:
	return button.get_global_transform_with_canvas() * (button.size / 2.0)


func _move_to(button: Control) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = _point(button)
	button.get_viewport().push_input(motion, true)


func _mouse_button(button: Control, pressed: bool, mouse_button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = _point(button)
	event.button_index = mouse_button
	event.pressed = pressed
	button.get_viewport().push_input(event, true)


func _click(button: Control, mouse_button := MOUSE_BUTTON_LEFT) -> void:
	_move_to(button)
	_mouse_button(button, true, mouse_button)
	_mouse_button(button, false, mouse_button)


func _hold(button: Control) -> void:
	_move_to(button)
	_mouse_button(button, true)
	await _wait_msec(button.get_tree(), 380)
	_mouse_button(button, false)


func _wait_msec(tree: SceneTree, duration: int) -> void:
	var until := Time.get_ticks_msec() + duration
	while Time.get_ticks_msec() < until:
		await tree.process_frame


func test_reserve_during_enemy_playback_skip_then_choose_s2() -> void:
	await _play_insertion(true)


func test_reserve_during_enemy_playback_then_choose_only_defense() -> void:
	await _play_insertion(false)


func _start_room(configure := Callable()) -> BattleView:
	_insertion_commands = 0
	var tree := Engine.get_main_loop() as SceneTree
	var party := DEFAULTS.party.map(func(member: CharacterDefinition): return member.resource_path)
	var prepared := BattlePrepareRoom.prepare("mouse_insertion", "res://10_Content/Battle/Encounters/regular.tres", {"party": party})
	assert_eq(prepared.error, "")
	if prepared.entry == null:
		return null
	var entry: BattleEntry = prepared.entry
	entry.initial.units[MEDIC].charge = 100
	entry.initial.units[GUARD].charge = 90
	entry.initial.units[BREAKER].charge = 95
	entry.initial.units[BREAKER].energy = 0
	entry.initial.units[BREAKER].hp -= 25
	entry.initial.units["e:left"].merge({"hp": 1000, "max_hp": 1000}, true)
	if configure.is_valid():
		configure.call(entry)
	var room := preload("res://30_BattleRoom/BattleRoom.tscn").instantiate() as BattleRoom
	register_cleanup(room.queue_free)
	room.observer_window_enabled = false
	assert_eq(room.prepare_entry(entry, func(_result): return true, "res://20_World/10_Lobby/Lobby.tscn"), "")
	room.command_resolved.connect(_record)
	tree.root.add_child(room)
	await tree.process_frame
	return room.get_node("%BattleView")


func _play_insertion(skip_parent_playback: bool) -> void:
	var view: BattleView = await _start_room()
	var tree := view.get_tree()
	var field: Control = view.get_node("%FieldUnits")
	var bar: Control = view.get_node("%ShotControls")
	var s1: Button = view.get_node("%Skill1")
	var s2: Button = view.get_node("%Skill2")
	var defend: Button = view.get_node("%Defend")
	var ultimate: Button = view.get_node("%Ultimate")
	var skip: Button = view.get_node("%SkipPlayback")
	assert_false(bar.visible)
	assert_eq(bar.get_children().filter(func(control): return control is Button), [s1, s2, defend, ultimate])
	assert_eq(field.get_node("Ally2/Meters/Charge").max_value, 95.0)
	assert_false(field.get_node("Enemy1/Meters/Charge").visible)
	assert_false(field.get_node("Enemy1/Meters/UltimateCounter").visible)
	assert_true(field.get_node("Enemy2/Meters/UltimateCounter").visible)
	for slot in range(1, 5):
		var step: int = _update.state.step
		_click(field.get_node("Ally%d" % slot))
		assert_true(bar.visible)
		assert_eq(_update.state.step, step)
		_click(s1)
		_click(field.get_node("Enemy1"))
		assert_eq(_command.type, "shot")
		assert_eq(_update.state.units[MEDIC].charge, 100)
		_click(skip)
	var deadline := Time.get_ticks_msec() + 3000
	while _command.type != "enemy" and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	assert_eq(_command.type, "enemy")
	if _command.type != "enemy":
		return
	var enemy_cast := _update
	var medic: Button = field.get_node("Ally1")
	var breaker: Button = field.get_node("Ally2")
	_click(medic)
	assert_eq(_command.type, "insertion")
	assert_eq(_command.actor, MEDIC)
	assert_false(_command.has("skill"))
	assert_false(_command.has("selected_target"))
	assert_eq(_update.kind, "reservation")
	assert_false(bar.visible)
	assert_eq(_update.state.units[MEDIC].charge, 100)
	assert_eq(_update.state.units[MEDIC].energy, enemy_cast.state.units[MEDIC].energy)
	_click(medic)
	assert_eq(_insertion_commands, 1)
	if skip_parent_playback:
		_click(skip)
	else:
		deadline = Time.get_ticks_msec() + 5000
		while _update.kind == "reservation" and Time.get_ticks_msec() < deadline:
			await tree.process_frame
	assert_eq(_update.kind, "publication")
	assert_eq([_update.window.kind, _update.window.side, _update.window.actors], ["action", "ally", [MEDIC]])
	assert_eq(_update.window.turn_kind, BattleTurnState.INSERTED)
	assert_eq(_update.state.units[MEDIC].charge, 0)
	assert_eq(_update.state.units[MEDIC].energy, enemy_cast.state.units[MEDIC].energy)
	assert_true(bar.visible)
	assert_false(defend.disabled)
	if skip_parent_playback:
		_click(s2)
		_click(breaker)
		assert_eq(_insertion_commands, 1, "A full teammate can be chosen as a skill target")
		assert_eq(s2.theme_type_variation, &"Targeting")
		_click(breaker)
		assert_eq([_command.type, _command.skill, _command.selected_target], ["shot", "medic_heal", BREAKER])
		assert_eq(_update.state.units[MEDIC].charge, 20)
		assert_eq(_update.state.units[MEDIC].energy, enemy_cast.state.units[MEDIC].energy - 20)
		assert_eq(_update.state.units[BREAKER].energy, mini(enemy_cast.state.units[BREAKER].energy + 18,
			enemy_cast.state.units[BREAKER].max_energy))
		assert_true(_update.state.units[BREAKER].hp > enemy_cast.state.units[BREAKER].hp)
	else:
		_click(defend)
		assert_eq([_command.type, _command.skill, _command.selected_target], ["shot", "recover", MEDIC])
	_click(skip)
	assert_eq(_update.state.insert_turns.size(), 0)
	assert_eq([_update.window.side, _update.window.kind], ["enemy", "action"])


func test_medic_ultimate_visibility_cancel_target_and_inserted_cast() -> void:
	var view: BattleView = await _start_room(func(entry: BattleEntry):
		var unit := entry.catalog.unit("breaker")
		unit.skills.erase(unit.equipped_skill("ultimate")))
	var medic: Button = view.get_node("%FieldUnits/Ally1")
	var breaker: Button = view.get_node("%FieldUnits/Ally2")
	var ultimate: Button = view.get_node("%Ultimate")
	var marker_key := BattlePowerInstance.key(INSERTED_MARKER, MEDIC, MEDIC)
	var regular_id: String = _update.window.turn_ids[MEDIC]
	_click(medic)
	assert_true(ultimate.is_visible_in_tree())
	assert_true(ultimate.disabled)
	assert_true(ultimate.tooltip_text.contains(INSERTED_MARKER.display_name))
	var step: int = _update.state.step
	_click(ultimate)
	assert_eq(_update.state.step, step)
	_click(breaker)
	assert_false(ultimate.is_visible_in_tree())
	_click(medic)
	assert_true(ultimate.is_visible_in_tree())
	assert_true(ultimate.disabled)

	await _hold(medic)
	assert_eq(_insertion_commands, 1)
	assert_eq(_update.window.actors, [MEDIC])
	assert_false(ultimate.disabled)
	var inserted_id: String = _update.window.turn_id
	var marker: Dictionary = _update.state.units[MEDIC].powers[marker_key]
	_click(ultimate)
	assert_eq(ultimate.theme_type_variation, &"Targeting")
	_click(breaker, MOUSE_BUTTON_RIGHT)
	assert_eq(ultimate.theme_type_variation, &"")
	assert_false(view.get_node("%TargetName").visible)
	assert_eq(_update.window.turn_id, inserted_id)
	assert_eq(_update.state.units[MEDIC].powers[marker_key], marker)

	_click(ultimate)
	_click(breaker)
	assert_eq(view.get_node("%TargetName").text, _update.state.units[BREAKER].name)
	_click(breaker)
	assert_eq([_command.type, _command.skill, _command.selected_target, _command.turn_id],
		["shot", "medic_ultimate", BREAKER, inserted_id])
	var paid: Array = _update.facts.filter(func(f): return f.get("reason") == "skill_cost")
	var actions: Array = _update.facts.filter(func(f): return f.kind == "action_started")
	assert_eq(paid.size(), 1)
	assert_eq(actions.size(), 1)
	if paid.size() == 1 and actions.size() == 1:
		assert_eq([paid[0].power_instance_id, paid[0].action_id], [marker.instance_id, actions[0].action_id])
		assert_true(paid[0].fact_sequence < actions[0].fact_sequence)
	assert_false(_update.state.units[MEDIC].powers.has(marker_key))
	var recent: Button = view.get_node("%BattleHistory").get_child(0)
	assert_eq(recent.text, "U")
	assert_true(recent.tooltip_text.contains("插入"))
	assert_true(recent.tooltip_text.contains(_update.state.units[BREAKER].name))
	_click(view.get_node("%SkipPlayback"))
	assert_true(_update.state.insert_turns.is_empty())
	assert_eq(_update.window.turn_ids[MEDIC], regular_id)
	assert_eq(_update.state.turns[MEDIC].status, BattleTurnState.OPEN)
	assert_true(ultimate.is_visible_in_tree())
	assert_true(ultimate.disabled)


func test_equipped_ultimate_with_its_price_but_no_target_stays_visible_and_disabled() -> void:
	var view: BattleView = await _start_room(func(entry: BattleEntry):
		var medic := entry.catalog.unit("medic")
		var skill := medic.equipped_skill("ultimate").duplicate() as BattleSkill
		skill.id = "other_ally_ultimate"
		skill.target_rule = BattleSkill.Target.OTHER_ALLY
		preload("res://tests/support/battle_test_content.gd").equip(entry.catalog, medic, skill)
		for actor: String in entry.initial.allies:
			if actor != MEDIC and not actor.is_empty():
				entry.initial.units[actor].hp = 0)
	await _hold(view.get_node("%FieldUnits/Ally1"))
	assert_eq(_update.window.actors, [MEDIC])
	assert_true(_update.state.units[MEDIC].powers.has(BattlePowerInstance.key(INSERTED_MARKER, MEDIC, MEDIC)))
	assert_true(_update.player_options[MEDIC].ultimate.targets.is_empty())
	var button: Button = view.get_node("%Ultimate")
	assert_true(button.is_visible_in_tree())
	assert_true(button.disabled)
	assert_true(button.tooltip_text.contains(INSERTED_MARKER.display_name))


func test_medic_can_spend_the_saved_marker_from_her_regular_skill_bar() -> void:
	var view: BattleView = await _start_room()
	var medic: Button = view.get_node("%FieldUnits/Ally1")
	var breaker: Button = view.get_node("%FieldUnits/Ally2")
	var ultimate: Button = view.get_node("%Ultimate")
	var marker_key := BattlePowerInstance.key(INSERTED_MARKER, MEDIC, MEDIC)
	var regular_id: String = _update.window.turn_ids[MEDIC]
	await _hold(medic)
	var marker_id: String = _update.state.units[MEDIC].powers[marker_key].instance_id
	_click(view.get_node("%Skill2"))
	_click(breaker)
	_click(breaker)
	assert_eq(_command.skill, "medic_heal")
	assert_eq(_update.state.units[MEDIC].charge, 20)
	assert_eq(_update.state.units[MEDIC].powers[marker_key].instance_id, marker_id)
	_click(view.get_node("%SkipPlayback"))
	assert_eq(_update.window.turn_ids[MEDIC], regular_id)
	assert_true(ultimate.is_visible_in_tree())
	assert_false(ultimate.disabled)
	_click(ultimate)
	# The same caster's last friendly target is already selected.
	_click(breaker)
	assert_eq([_command.skill, _command.turn_id, _command.selected_target], ["medic_ultimate", regular_id, BREAKER])
	assert_false(_update.state.units[MEDIC].powers.has(marker_key))
	assert_eq(_update.state.turns[MEDIC].status, BattleTurnState.FINISH)
	assert_eq(_insertion_commands, 1)
	_click(view.get_node("%SkipPlayback"))
	assert_false(view.get_node("%ShotControls").is_visible_in_tree())


func test_hold_submits_once_before_release_and_allows_only_one_cast() -> void:
	var view: BattleView = await _start_room()
	var medic: Button = view.get_node("%FieldUnits/Ally1")
	var hint: Label = view.get_node("%Status").get_node("%Hint")
	var step: int = _update.state.step
	var regular: Dictionary = _update.state.turns[MEDIC]
	_click(medic)
	assert_true(hint.text.contains("长按"))
	_mouse_button(medic, true)
	await _wait_msec(view.get_tree(), 150)
	assert_eq(_update.state.step, step)
	await _wait_msec(view.get_tree(), 240)
	assert_eq(_insertion_commands, 1, "The threshold submits while the mouse is still down")
	assert_eq(_update.window.turn_kind, BattleTurnState.INSERTED)
	assert_eq(_update.window.actors, [MEDIC])
	assert_eq(_update.state.units[MEDIC].charge, 0)
	_mouse_button(medic, false)
	assert_eq(_insertion_commands, 1)
	_click(view.get_node("%Skill2"))
	_click(medic, MOUSE_BUTTON_RIGHT)
	assert_eq(_update.window.actors, [MEDIC], "Cancelling a target leaves the paid Turn open")
	_click(view.get_node("%Defend"))
	assert_eq(_command.skill, "recover")
	_click(view.get_node("%SkipPlayback"))
	assert_eq(_update.state.turns[MEDIC], regular)
	assert_true(_update.state.insert_turns.is_empty())


func test_selection_survives_another_actors_reservation() -> void:
	var view: BattleView = await _start_room()
	var field: Control = view.get_node("%FieldUnits")
	await _hold(field.get_node("Ally1"))
	var s1: Button = view.get_node("%Skill1")
	_click(s1)
	_click(field.get_node("Enemy2"))
	var previous_target: String = view.get_node("%TargetName").text
	var previous_turn: String = _update.window.turn_id
	_click(field.get_node("Ally2"))
	assert_eq(_update.kind, "reservation")
	assert_eq(_command.actor, BREAKER)
	assert_eq(_update.window.actors, [MEDIC])
	assert_eq(_update.window.turn_id, previous_turn)
	assert_eq(s1.theme_type_variation, &"Targeting")
	assert_eq(view.get_node("%TargetName").text, previous_target)
	_click(field.get_node("Enemy2"))
	assert_eq([_command.type, _command.actor, _command.turn_id], ["shot", MEDIC, previous_turn])
	_click(view.get_node("%SkipPlayback"))
	assert_eq(_update.window.actors, [BREAKER])


func test_hold_during_own_instant_playback_can_repeat_the_defend_in_a_child_turn() -> void:
	var view: BattleView = await _start_room()
	var field: Control = view.get_node("%FieldUnits")
	var guard: Button = field.get_node("Ally4")
	var medic: Button = field.get_node("Ally1")
	var defend: Button = view.get_node("%Defend")
	var skip: Button = view.get_node("%SkipPlayback")
	var regular_id: String = _update.window.turn_ids[GUARD]
	var original_speed := Engine.time_scale
	Engine.time_scale = 0.5
	register_cleanup(func(): Engine.time_scale = original_speed)
	_click(guard)
	assert_eq(defend.text, "D")
	_click(defend)
	_click(medic)
	_click(medic)
	assert_eq([_command.type, _command.skill], ["shot", "guard"])
	assert_eq(_update.state.turns[GUARD].status, "open")
	await _hold(guard)
	assert_eq(_update.kind, "reservation")
	assert_eq(_update.state.units[GUARD].charge, 90)
	assert_false(view.get_node("%ShotControls").visible)
	_click(skip)
	assert_eq(_update.state.units[GUARD].charge, 0)
	assert_eq(_update.window.actors, [GUARD])
	assert_false(defend.disabled)
	assert_eq(defend.text, "D")
	var inserted_id: String = _update.window.turn_id
	assert_ne(inserted_id, regular_id)
	_click(defend)
	_click(medic)
	assert_eq([_command.type, _command.skill, _command.turn_id], ["shot", "guard", inserted_id])
	_click(skip)
	assert_eq(_update.window.turn_ids[GUARD], regular_id)
	assert_eq(_update.state.turns[GUARD].used_skills, {"guard": true})
	assert_eq(_insertion_commands, 1)
	_click(guard)
	assert_eq(defend.tooltip_text, "End Turn（结束当前角色的回合）")
	assert_eq(defend.text, "E")
	_click(medic)
	assert_eq(defend.text, "D")
	_click(guard)
	assert_eq(defend.text, "E")
	_click(defend)
	assert_eq([_command.type, _command.actor, _command.turn_id], ["end_turn", GUARD, regular_id])
	assert_eq(_update.state.turns[GUARD].status, BattleTurnState.CLOSED)


func test_aborting_a_hold_does_not_turn_its_release_into_a_short_click() -> void:
	var view: BattleView = await _start_room()
	var field: Control = view.get_node("%FieldUnits")
	var guard: Button = field.get_node("Ally4")
	var medic: Button = field.get_node("Ally1")
	var bar: Control = view.get_node("%ShotControls")
	var step: int = _update.state.step
	for cancel_by_drag: bool in [true, false]:
		_move_to(medic)
		_mouse_button(medic, true)
		if cancel_by_drag:
			_move_to(guard)
			_move_to(medic)
		else:
			_click(medic, MOUSE_BUTTON_RIGHT)
		await _wait_msec(view.get_tree(), 380)
		_mouse_button(medic, false)
		assert_false(bar.visible)
		assert_eq(_update.state.step, step)
	assert_eq(_insertion_commands, 0)


func test_short_tap_inserts_before_and_after_regular_finish() -> void:
	var view: BattleView = await _start_room()
	var field: Control = view.get_node("%FieldUnits")
	var s1: Button = view.get_node("%Skill1")
	var skip: Button = view.get_node("%SkipPlayback")
	var enemy: Button = field.get_node("Enemy1")
	for phase: String in ["finish", "closed"]:
		var actor := MEDIC if phase == "finish" else BREAKER
		var seat: Button = field.get_node("Ally1" if phase == "finish" else "Ally2")
		_click(seat)
		_click(s1)
		_click(enemy)
		assert_eq(_command.type, "shot")
		if phase == "closed":
			_click(skip)
		assert_eq(_update.state.turns[actor].status, phase)
		_click(seat)
		assert_eq(_command.type, "insertion")
		if phase == "finish":
			assert_eq(_update.kind, "reservation")
			_click(skip)
		assert_eq(_update.window.actors, [actor])
		assert_eq(_update.state.turns[actor].status, phase)
		_click(s1)
		_click(enemy)
		assert_eq(_command.type, "shot")
		_click(skip)
		assert_eq(_update.state.turns[actor].status, "closed")


func test_boss_power_payment_has_one_report_row_and_is_removed_before_the_replayed_cast() -> void:
	var party := DEFAULTS.party.map(func(member: CharacterDefinition): return member.resource_path)
	var prepared := BattlePrepareRoom.prepare("counter_payment_display", "res://10_Content/Battle/Encounters/regular.tres", {"party": party})
	assert_eq(prepared.error, "")
	if prepared.entry == null:
		return
	var entry: BattleEntry = prepared.entry
	var boss_id := "e:boss"
	var boss := entry.catalog.unit("boss")
	# Reach the production counter skill through the first actual loss.
	boss.counter_type = "own_health_lost"
	boss.counter_count = 1
	var boss_unit: Dictionary = entry.initial.units[boss_id]
	boss_unit.ultimate_counter.remaining = 1
	boss_unit.energy = 0
	var session := BattleSession.new(entry.initial, entry.catalog)
	var opened := session.begin()
	var hit := session.submit(BattleIntent.action(opened.window, BREAKER, "breaker_single", boss_id))
	assert_eq(hit.error, "")
	var counter := session.complete_playback(hit.window.playback_id)
	assert_eq(counter.error, "")
	var payments := counter.facts.filter(func(f): return f.get("reason") == "skill_cost")
	assert_eq(payments.size(), 1)
	if payments.size() != 1:
		return
	var paid: Dictionary = payments[0]
	var timeline := BattleRecordTimeline.new("counter_payment_display", BattleCatalogReport.describe(entry.catalog))
	timeline.record_step({"type": "complete_playback", "playback_id": hit.window.playback_id}, counter.to_dictionary())
	var titles := []
	var reported_order := []
	for item: Dictionary in timeline.items:
		for row: Dictionary in item.rows:
			var raw := timeline.raw_record(item, row)
			match row.kind:
				"insertion_inserted", "turn_started":
					if raw.details.get("actor") == boss_id:
						reported_order.append(row.kind)
				"power_changed":
					if raw.details.get("after", {}).get("instance_id") == paid.power_instance_id:
						reported_order.append("marker_granted")
				"action_started":
					if raw.details.action.get("skill") == boss.counter_skill.id:
						reported_order.append(row.kind)
			if row.get("fact_sequence") != paid.fact_sequence:
				continue
			reported_order.append("payment")
			var source := timeline.source_fact(raw)
			assert_eq([source.action_id, source.power_instance_id], [paid.action_id, paid.power_instance_id])
			titles.append(row.title)
	assert_eq(reported_order, ["insertion_inserted", "marker_granted", "turn_started", "payment", "action_started"])
	assert_eq(titles.size(), 1)
	if titles.size() == 1:
		assert_true(titles[0].contains(boss.counter_skill.display_name), str(titles[0]))
		assert_true(titles[0].contains(boss.inserted_turn_power.display_name), str(titles[0]))
		assert_true(titles[0].contains("消耗"), str(titles[0]))

	var tree := Engine.get_main_loop() as SceneTree
	var playback := BattlePlayback.new()
	register_cleanup(playback.queue_free)
	tree.root.add_child(playback)
	playback.catalog = entry.catalog
	var frames := []
	var receipts := []
	playback.completed.connect(func(id: String): receipts.append(id))
	playback.fact_revealed.connect(func(fact: Dictionary, _caption: String):
		var held: Dictionary = playback.frame.units[boss_id].powers.get(paid.power_key, {})
		if fact.get("power_instance_id") == paid.power_instance_id or fact.kind == "action_started":
			frames.append([fact.kind, held.get("instance_id", ""), fact.get("action_id", "")]))
	playback.start(counter.previous, counter.state, counter.facts, counter.window.playback_id)
	var deadline := Time.get_ticks_msec() + 5000
	while playback.playing and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	assert_eq(frames, [["power_changed", paid.power_instance_id, ""], ["power_changed", "", paid.action_id],
		["action_started", "", paid.action_id]])
	assert_eq(receipts, [counter.window.playback_id])
	var final_frame := playback.frame.duplicate(true)
	# Skip as soon as the grant is visible, while its later payment is still queued for playback.
	playback.fact_revealed.connect(func(fact: Dictionary, _caption: String):
		if fact.kind == "power_changed" and fact.after.get("instance_id") == paid.power_instance_id:
			playback.skip())
	playback.start(counter.previous, counter.state, counter.facts, counter.window.playback_id)
	deadline = Time.get_ticks_msec() + 5000
	while playback.playing and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	assert_eq(receipts, [counter.window.playback_id, counter.window.playback_id])
	assert_eq(playback.frame, final_frame)
	assert_false(playback.frame.units[boss_id].powers.has(paid.power_key))
