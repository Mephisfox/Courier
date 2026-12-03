extends SceneTree
## @GenDomain: [tests][Combat][Acceptance][Rev: 22] Drive an isolated lobby-to-map battle and exercise playback, rollback and retry
## @GenChain: [World entry, authored loadouts and real scene buttons] -> (compare every command against a direct session) -> [Replayable facts, menus, terminal and persistence evidence]
## @GenUnit: Return: Process status and optional independent room and direct traces | SafeOverflow: Time out on missing handoff
## @Invariant: Authority: Acceptance inputs and expectations | LegalPath: Use public room input and production AI | Never: Modify a live combat table or write a normal gameplay save

const LOCATION := "test_battle"
const VIEW := "BattleView/ReferenceFrame/"
const CHARACTERS := "res://10_Content/Characters/Ally/"
const ENEMIES := "res://10_Content/Characters/Enemies/"
const BREAKER_PATH := CHARACTERS + "凯德/character.tres"
const MEDIC_PATH := CHARACTERS + "米菈/character.tres"
const WARDEN_PATH := CHARACTERS + "罗恩/character.tres"
const DUELIST_PATH := CHARACTERS + "塞琳/character.tres"
const FORMATION := [BREAKER_PATH, MEDIC_PATH, CHARACTERS + "莉薇娅/character.tres",
	CHARACTERS + "阿尔班/character.tres", CHARACTERS + "伊莱/character.tres"]
const PRACTICE := "res://10_Content/Battle/Encounters/Practice/practice.tres"
const OPENING_REVISION := 4
const Trace := preload("res://tests/support/battle_trace_export.gd")
const Replay := preload("res://tests/support/direct_battle_replay.gd")
var _save_dir := ""
var _stage := "composition"
var _mode := "normal"
var _encounter := ""
var _initial_energy := 6
var _member := "塞琳"
var _preferred_slot := "skill_1"
var _actor_order := PackedStringArray()
var _verify_rollback := false
var _loop_rule: BattleEventReaction
var _failed_receipt := ""
var _retried := false
var _explore_actor := ""
var _save_store := ProfileSaveStore.new()
var _trace: Trace
var _direct: Replay
var _latest: Dictionary
var _reserved := false
var _presented := 0
var _skips := 0
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			_stage = arg.trim_prefix("--stage=")
		elif arg.begins_with("--mode="):
			_mode = arg.trim_prefix("--mode=")
		elif arg.begins_with("--encounter="):
			_encounter = arg.trim_prefix("--encounter=")
		elif arg.begins_with("--initial-energy="):
			_initial_energy = arg.trim_prefix("--initial-energy=").to_int()
		elif arg.begins_with("--member="):
			_member = arg.trim_prefix("--member=")
		elif arg == "--verify-counter-rollback":
			_verify_rollback = true
		elif arg.begins_with("--actor-order="):
			_actor_order = arg.trim_prefix("--actor-order=").split(",", false)
		elif arg.begins_with("--preferred-slot="):
			_preferred_slot = arg.trim_prefix("--preferred-slot=")
		elif arg.begins_with("--save-dir="):
			_save_dir = arg.trim_prefix("--save-dir=").simplify_path()
	var default_dir := ProjectSettings.globalize_path("res://saves").simplify_path().to_lower()
	if not _require(_save_dir.is_absolute_path() and _save_dir.trim_suffix("/").to_lower() != default_dir
			and _mode in ["normal", "skip", "without_observer_window"] and _stage in ["opening", "finish", "composition", "explore"],
			"Specify an isolated absolute --save-dir and a supported mode and stage"):
		return
	if _stage != "finish" and not _require(_save_store.read_latest(_save_dir)["status"] == "new", "Start from a fresh independent save"):
		return
	Engine.time_scale = 8
	create_timer(90, true, false, true).timeout.connect(func(): _require(false, "Scene test timed out in " + _stage))
	_trace = Trace.new(_stage + "_" + _mode)
	if not _require(change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) == OK, "Load production lobby"):
		return
	await scene_changed
	if _stage == "opening":
		if not await _prepare_world():
			return
	elif _stage == "finish":
		var saved: Dictionary = _profile().snapshot()
		if not _require(_revision() == OPENING_REVISION and saved["party"] == FORMATION and saved["currency"] == 9
				and not _profile().location_cleared(LOCATION), "Restart with the prior draw and saved formation"):
			return
	else:
		if not _prepare_practice():
			return
	_press(current_scene, "Layout/Main/Body/RightMenu/Map")
	await scene_changed
	if not _encounter.is_empty():
		(current_scene.get_node("%TestBattle") as BattleLocation).encounter_path = _encounter
	root.child_entered_tree.connect(_observe_room)
	_press(current_scene, "%TestBattle")
	await process_frame
	if not _require(current_scene is BattleRoom or current_scene == null,
			"Map accepted entry " + (str(current_scene.get_node("%MapStatus").text) if current_scene is not BattleRoom and current_scene != null else "")):
		return
	while current_scene is not BattleRoom or _latest.is_empty():
		await process_frame
	var room := current_scene as BattleRoom
	var reader_attached := room.get_node_or_null("ObserverWindow") != null
	if not _require(reader_attached == (_mode != "without_observer_window"), "Run with the requested ObserverWindow presence"):
		return
	_trace.record_room_records([{"point": "reader_configuration", "observer_window_attached": reader_attached}])
	var blocker := ""
	if _stage == "finish":
		blocker = _save_dir.path_join("save-a.dat.tmp")
		if not _require(DirAccess.make_dir_absolute(blocker) == OK, "Interrupt the next test save"):
			return
	if not await _drive(room):
		return
	if _stage == "opening":
		_press(room, VIEW + "TableControls/Leave")
		await scene_changed
		if not _require(current_scene.name == "Map" and _revision() == OPENING_REVISION and not _profile().location_cleared(LOCATION),
				"Leaving an unfinished fight preserves the formation and revision"):
			return
	else:
		if _stage == "composition" and (not _verify_build() or not _verify_transcript(room)):
			return
		if not await _return_result(room, blocker):
			return
	if not _require(_skips > 0 if _mode == "skip" else _skips == 0 and _presented > 0,
			"Observe the requested playback path in the room"):
		return
	if not _write_traces():
		return
	print("PASS room ", _stage, " ", _mode, " commands=", _trace.steps.size(), " direct=", _direct.compared_steps)
	quit(0)


func _prepare_world() -> bool:
	if not _require(_battle_content_is_cold(), "Booting the lobby keeps battle resources unloaded"):
		return false
	var initial: Dictionary = _profile().snapshot()
	if not _require(initial["owned"] == initial["party"] and initial["owned"].size() == 5
			and initial["currency"] == 0, "New game opens with the configured five characters and zero currency"):
		return false
	_press(current_scene, "Layout/Main/Body/RightMenu/Gacha")
	await scene_changed
	_press(current_scene, "%Claim")
	_press(current_scene, "%Draw")
	var drawn: Dictionary = _profile().snapshot()
	var acquired: String = drawn["owned"].back()
	var character := load(acquired) as CharacterDefinition
	if not _require(_revision() == 2 and acquired in [DUELIST_PATH, WARDEN_PATH] and drawn["currency"] == 9
			and character != null and character.display_name in current_scene.get_node("%DrawStatus").text,
			"Standard pool gives an unowned character by resource name and saves the balance"):
		return false
	_press(current_scene, "Layout/Rows/Header/Back")
	await scene_changed
	_press(current_scene, "Layout/Main/Body/RightMenu/Party")
	await scene_changed
	_press(current_scene, "Layout/Rows/Body/Formation/Slot1")
	var pick := current_scene.find_child("Pick_凯德", true, false) as Button
	var acquired_button := current_scene.find_child("Pick_" + acquired.get_base_dir().get_file(), true, false) as Button
	if not _require(pick != null and pick.is_visible_in_tree() and pick.text == "凯德"
			and acquired_button != null and acquired_button.text == character.display_name and _battle_content_is_cold(),
			"Party picker shows both starter and newly drawn characters with names from their folders"):
		return false
	pick.pressed.emit()
	_press(current_scene, "Layout/Rows/Footer/Save")
	if not _require(_revision() == 3 and _profile().snapshot()["party"] == FORMATION, "Formation saved through Party"):
		return false
	var candidate: Dictionary = _profile().snapshot()
	candidate["battle_modifiers"] = {"units": {
		MEDIC_PATH: {"opening_energy_delta": -5, "opening_charge_delta": 7},
		BREAKER_PATH: {"opening_charge_delta": 100},
		WARDEN_PATH: {"opening_charge_delta": 12},
	}}
	if not _require(_profile().commit(candidate).is_empty() and _revision() == OPENING_REVISION, "Install a saved World modifier for this run"):
		return false
	_press(current_scene, "Layout/Rows/Header/Back")
	await scene_changed
	return true


func _prepare_practice() -> bool:
	if _stage == "composition" or _encounter.is_empty():
		_encounter = PRACTICE
	var party: Dictionary = _profile().snapshot()
	if _stage == "explore":
		var path := CHARACTERS.path_join(_member).path_join("character.tres")
		if not _require(_member == _member.get_file() and ResourceLoader.exists(path)
				and _preferred_slot in ["skill_1", "skill_2"], "Choose an ally folder and a regular skill slot"):
			return false
		var member := load(path) as CharacterDefinition
		var loadout := load(member.combat_path) as BattleLoadout
		if not _require(_initial_energy >= 0 and _initial_energy <= loadout.max_energy, "Choose energy within the member's capacity"):
			return false
		_explore_actor = "a:" + member.id
		if path not in party["owned"]:
			party["owned"].append(path)
		var old_seat: int = party["party"].find(path)
		if old_seat >= 0:
			party["party"][old_seat] = party["party"][2]
		party["party"][2] = path
		party["battle_modifiers"] = {"units": {path: {"opening_energy_delta": _initial_energy - loadout.max_energy,
			"opening_charge_delta": BattleResourceScale.MAX_CHARGE}}}
		return _require(_profile().commit(party).is_empty(), "Save the selected member, starting energy and ultimate charge in World")
	if not _require(_initial_energy >= 1 and _initial_energy <= 26, "Initial energy must leave room for the regular turn and the charm"):
		return false
	party["owned"].append(DUELIST_PATH)
	party["party"][2] = DUELIST_PATH
	party["battle_modifiers"] = {"units": {DUELIST_PATH: {"opening_energy_delta": _initial_energy - 40},
		MEDIC_PATH: {"opening_charge_delta": 100}}}
	return _require(_profile().commit(party).is_empty(), "Equip the authored party through World")


func _observe_room(node: Node) -> void:
	if node is not BattleRoom:
		return
	var room := node as BattleRoom
	if _mode == "without_observer_window":
		room.observer_window_enabled = false
	var entry: BattleEntry = room.get("_entry")
	if _verify_rollback:
		var fixture := preload("res://tests/support/battle_test_content.gd")
		var child := fixture.damage_skill("retry_follow_up", 1, 0)
		_loop_rule = fixture.reaction("retry_loop", "action_finished", "source", [],
			[fixture.operation("request_action", "event.selected_target", {}, child)])
		fixture.give_reaction(entry.catalog, entry.catalog.unit("boss"), _loop_rule)
	_direct = Replay.new(entry, not OS.get_environment("MAGICAL_DIRECT_TRACE").is_empty())
	room.records_observed.connect(_trace.record_room_records)
	room.records_observed.connect(func(records: Array):
		for row: Dictionary in records:
			if row.get("point") == "playback":
				if row.get("kind") == "playback_skipped":
					_skips += 1
				elif row.get("fact_sequence", 0) > 0:
					_presented += 1)
	room.command_resolved.connect(func(command: Dictionary, update: Dictionary):
		_trace.record_step(command, update)
		var error := _direct.compare(command, update)
		if not _require(error.is_empty(), "Direct comparison: " + error):
			return
		if _verify_rollback and update.status == "rolled_back" and _failed_receipt.is_empty():
			var session: BattleSession = room.get("_session")
			_failed_receipt = command.playback_id
			_require(session.checkpoint() == _latest.state and update.get("facts", []).is_empty()
				and _latest.state.units["e:boss"].ultimate_counter.remaining == 0
				and BattleInsertionState.insertion_reserved(_latest.state, "ultimate", "e:boss"),
				"Failed child preserves the entire committed parent, ready counter and reservation")
			return
		_latest = update
		_require(not update.has("error"), "Admission: " + str(update.get("error", ""))))


func _drive(room: BattleRoom) -> bool:
	while not _failed:
		var session: BattleSession = room.get("_session")
		var window := session.current_opportunity()
		var playback: BattlePlayback = room.get_node("BattleView").get("_playback")
		if _verify_rollback and not _failed_receipt.is_empty() and not _retried:
			if not _require(window.playback_id == _failed_receipt and room.get_node("%BattleView").get_node("%SkipPlayback").text == "重试回合推进",
					"Room offers retry of exactly the failed receipt"):
				return false
			_loop_rule.conditions = [{"left": "event.skill", "compare": "eq", "right": "health_ultimate"}]
			_retried = true
			_press(room, VIEW + "TableControls/SkipPlayback")
			continue
		if window.kind == "terminal":
			if _verify_rollback and not _require(_retried, "Exercise the real room retry control"):
				return false
			return _require(room.get_node("%ResultPanel").visible and not _trace.steps.is_empty(), "Present terminal result")
		if _stage == "opening" and _trace.steps.size() >= 3 and window.kind == "action" and window.side == "ally":
			return true
		if window.kind == "playback":
			if not _reserved and _stage == "composition" and _latest["facts"].any(
					func(f): return f["kind"] == "action_finished" and f["actor"] == "a:breaker"):
				var ultimate: Dictionary = _latest["player_options"].get("a:medic", {}).get("ultimate", {})
				if "a:medic" in ultimate.get("targets", []):
					_reserved = true
					room._intent_requested(BattleIntent.ultimate(window, "a:medic", ultimate["skill_id"], "a:medic"), "test_reservation")
			elif not _reserved and _stage == "explore" and window.side == "enemy" \
					and _latest["facts"].any(func(f): return f["kind"] == "health_lost"):
				var ultimate: Dictionary = _latest["player_options"].get(_explore_actor, {}).get("ultimate", {})
				var targets: Array = ultimate.get("targets", [])
				if not targets.is_empty():
					_reserved = true
					room._intent_requested(BattleIntent.ultimate(window, _explore_actor, ultimate["skill_id"], targets[0]),
						"explore_after_enemy_damage")
			if _mode == "skip" and playback.playing:
				_press(room, VIEW + "TableControls/SkipPlayback")
		elif window.kind == "action" and window.side == "ally":
			if not _choose_regular(room, window):
				return false
			if _stage == "composition" or (_mode == "skip" and playback.playing):
				# Reserve or skip in the opened window before a short animation can finish.
				continue
		elif window.kind == "last_chance":
			var slot: int = _latest["state"]["allies"].find(window.replacement_choices[0]) + 1
			_press(room, VIEW + "FieldUnits/Ally%d" % slot)
		await process_frame
	return false


func _choose_regular(room: BattleRoom, window: BattleWindow) -> bool:
	var actor: String = window.actors[0]
	for preferred in _actor_order:
		if preferred in window.actors:
			actor = preferred
			break
	var slot: int = _latest["state"]["allies"].find(actor) + 1
	var options: Dictionary = _latest["player_options"][actor]
	var chosen := "skill_1"
	if actor == _explore_actor and not options.get(_preferred_slot, {}).get("targets", []).is_empty():
		chosen = _preferred_slot
	elif _stage != "explore" and actor == "a:duelist" and _latest["state"]["round"] >= 3 and not options["skill_2"]["targets"].is_empty():
		chosen = "skill_2"
	if not _require(not options[chosen]["targets"].is_empty(), "The published menu offers the chosen slot"):
		return false
	var count := _trace.steps.size()
	_press(room, VIEW + "CrewCards/Card%d" % slot)
	var button := VIEW + "ShotControls/" + str({"skill_1": "Skill1", "skill_2": "Skill2"}[chosen])
	_press(room, button)
	if _trace.steps.size() == count:
		var targeting: PlayerTargetSelection = room.get_node("BattleView").get("_targeting")
		if _stage == "explore" and targeting.side == "allies" and targeting.target.is_empty():
			var ally: String = options[chosen]["targets"][0]
			var seat: int = _latest["state"]["allies"].find(ally) + 1
			_press(room, VIEW + "FieldUnits/Ally%d" % seat)
		_press(room, button)
	return _require(_trace.steps.size() > count, "Confirm a player action through the actual room buttons")


func _verify_build() -> bool:
	var saw_wave := false
	for step: Dictionary in _trace.steps:
		var update: Dictionary = step["result"]
		if not saw_wave and step["intent"].get("skill") == "paired_wave":
			var losses: Array = update["facts"].filter(func(f): return f["kind"] == "health_lost" and f["recipient"] == "a:duelist")
			var gains: Array = update["facts"].filter(func(f): return f["kind"] == "energy_changed" and f["recipient"] == "a:duelist")
			if not _require(losses.size() == 2 and gains.size() == 1 and gains[0]["actual_energy"] == 4
					and gains[0]["energy_before"] == _initial_energy + 10 and gains[0]["energy"] == _initial_energy + 14
					and losses[0]["action_id"] == losses[1]["action_id"] and losses[0]["damage_id"] != losses[1]["damage_id"]
					and losses[0]["fact_sequence"] < gains[0]["fact_sequence"] and gains[0]["fact_sequence"] < losses[1]["fact_sequence"],
					"Two losses in one cast, one synchronous +4 before the later loss"):
				return false
			saw_wave = true
		if saw_wave and update["window"]["kind"] == "action" and update["window"]["side"] == "ally":
			var offer: Dictionary = update["player_options"]["a:duelist"]["skill_2"]
			var available: bool = "e:trainer" in offer["targets"]
			return _require(offer["energy_cost"] == 20 and available == (_initial_energy + 14 >= 20)
					and _reserved and _trace.steps.any(func(s): return s.result.kind == "reservation"),
					"First subsequent ally window exposes exactly the predicted option; reservation also traversed")
	return _require(false, "Reach the first ally window after the paired enemy attack")


func _verify_transcript(room: BattleRoom) -> bool:
	if _mode == "without_observer_window":
		return true
	var observer := room.get_node("ObserverWindow") as ObserverWindow
	observer.open()
	var pane := observer.get_node("%Details") as RichTextLabel
	var logbook := observer.timeline_records
	var waves := logbook.items.filter(func(item): return item.title == "演武教官 施放「双重震波」")
	if not _require(not waves.is_empty(), "One history item opens the whole paired wave"):
		return false
	var wave: Dictionary = waves.front()
	observer._select_item(wave.id)
	var text := pane.get_parsed_text()
	var loss := text.find("#16  塞琳失血")
	var recovery := text.find("#17  塞琳精力 16 → 20")
	var second := text.find("#33  塞琳失血")
	var passed := text.find("#16  回气符 · 回气 · 条件通过", loss)
	if not _require(loss >= 0 and passed > loss and recovery > passed and second > recovery
			and text.find("#33  回气符 · 回气 · 已达触发次数上限（每次行动一次）", second) > second,
			"The two hits show their response, write, and exclusion in settlement order"):
		return false
	var fields := observer.get_node("%RawFields") as RichTextLabel
	var inspected: Array[int] = []
	for row: Dictionary in wave.rows:
		if row.kind != "event" or row.get("fact_sequence", 0) not in [16, 33]:
			continue
		pane.meta_clicked.emit(row)
		pane.meta_clicked.emit(row)
		var shown := fields.get_parsed_text()
		var published := "已发布事实 %d\n" % row.fact_sequence
		if not _require(observer.get_node("%FieldTitle").text == row.title and published in shown and shown.count("已发布事实 ") == 1
				and pane.get_parsed_text() == text, "Selecting a hit replaces the right-hand fields and preserves the transcript"):
			return false
		inspected.append(row.fact_sequence)
	if not _require(inspected == [16, 33], "Inspect both published hits in the paired wave"):
		return false
	var exported_item := _trace.item_for(wave.id)
	if not _require(exported_item.rows == wave.rows, "JSON export uses the same ordered evidence as the inspector"):
		return false
	var bookings := logbook.items.filter(func(item): return item.kind == "ultimate_reserved")
	if not _require(not bookings.is_empty(), "Find the medic reservation in history"):
		return false
	var booking: Dictionary = bookings.front()
	var path: Array = logbook.request_paths[booking.request_ids[0]]
	if not _require(path.map(func(endpoint): return endpoint.kind) == ["ultimate_reserved", "ultimate_inserted", "ultimate_resumed"],
			"Follow the same request through three published attempts"):
		return false
	observer._select_item(booking.id)
	if not _require(fields.get_parsed_text().is_empty(), "Changing the history item clears the previous step's fields"):
		return false
	for endpoint: Dictionary in [path.back(), path.front()]:
		pane.meta_clicked.emit("goto/%s|%d" % [endpoint.item_id, endpoint.sequence])
		if not _require(observer.get_node("%DetailTitle").text == logbook.item_for(endpoint.item_id).title,
				"Request links select the corresponding history item in either direction"):
			return false
	var path_to_export := _save_dir.path_join("observer.json")
	observer.get_node("%Export").pressed.emit()
	var dialog: FileDialog = observer.get_node("%SaveDialog")
	if not _require(dialog.visible, "The production export button opens the file picker"):
		return false
	dialog.file_selected.emit(path_to_export)
	dialog.hide()
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(path_to_export))
	if not _require(saved is Dictionary and saved.get("format_version") == BattleRecordTimeline.FORMAT_VERSION
			and saved.items.any(func(item): return item.id == wave.id and item.rows.size() == wave.rows.size())
			and saved.request_paths.has(booking.request_ids[0]), "The exported file resolves the inspected action and request"):
		return false
	observer.hide()
	return true


func _return_result(room: BattleRoom, blocker: String) -> bool:
	var delivery: BattleResultDelivery = room.get("_delivery")
	var result := delivery.result
	var button := room.get_node("%ResultPanel").get_node("%ResultButton") as Button
	if not _require(result != null and (_stage == "explore" or result.winner == "ally"), "World received the expected result"):
		return false
	if not blocker.is_empty():
		if not _require(not delivery.accepted and button.text == "重试保存" and _revision() == OPENING_REVISION
				and not _profile().location_cleared(LOCATION), "Failed save retains the terminal result and the old profile"):
			return false
		if not _require(DirAccess.remove_absolute(blocker) == OK, "Remove the empty save blocker made by this test"):
			return false
		button.pressed.emit()
		if not _require(delivery.result == result and _revision() == OPENING_REVISION + 1, "Retry commits the same result once"):
			return false
	var revision := _revision()
	if not _require(delivery.accepted and _profile().commit_battle_result(result).is_empty() and _revision() == revision,
			"Duplicate terminal delivery has no further save effect"):
		return false
	button.pressed.emit()
	await scene_changed
	if not _require(current_scene.name == "Map" and _profile().location_cleared(LOCATION) == (result.winner == "ally"),
			"Return to the correct saved map state"):
		return false
	_trace.record_room_records([{"point": "world_return", "scene": str(current_scene.name),
		"winner": result.winner, "location_cleared": _profile().location_cleared(LOCATION)}])
	return true


func _write_traces() -> bool:
	var output := OS.get_environment(Trace.OUTPUT_ENV)
	var direct := OS.get_environment("MAGICAL_DIRECT_TRACE")
	if not output.is_empty() and not _require(_trace.write(output) == OK, "Write room trace"):
		return false
	if not direct.is_empty() and not _require(_direct.trace.write(direct) == OK, "Write direct trace"):
		return false
	return true


func _battle_content_is_cold() -> bool:
	for path in [CHARACTERS + "凯德/combat.tres", "res://10_Content/Battle/Skills/medic_heal.tres",
			ENEMIES + "瓦尔克/combat.tres", ENEMIES + "瓦尔克/enemy.tres",
			"res://10_Content/Battle/Encounters/GuardDemo/guard_demo.tres", "res://30_BattleRoom/BattleRoom.tscn"]:
		if ResourceLoader.has_cached(path):
			return false
	return true


func _profile() -> Node:
	return root.get_node("Profile")


func _revision() -> int:
	return _save_store.read_latest(_save_dir).get("revision", 0)


func _press(scene: Node, path: String) -> void:
	var button := scene.get_node_or_null(path) as Button
	if _require(button != null and not button.disabled, "Enabled scene control " + path):
		button.pressed.emit()


func _require(passed: bool, reason: String) -> bool:
	if not passed and not _failed:
		_failed = true
		push_error("FAIL room " + _stage + " " + _mode + ": " + reason)
		quit(1)
	return passed
