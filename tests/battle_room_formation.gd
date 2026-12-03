extends SceneTree
## @GenDomain: [tests][Combat][Acceptance][Rev: 2] Verify live formation after ordinary player and AI actions
## @GenChain: [Isolated profile and authored formation encounters] -> (submit skills and observe scene playback and ObserverWindow) -> [Verified compact seats, fixed holes and replacement]
## @GenUnit: Return: Room acceptance exit code and optional trace | SafeOverflow: Bound scene and playback waits
## @Invariant: Authority: Live room acceptance | LegalPath: Enter from the map and exercise scene input | Never: Set a combat seat directly

const ObserverProbe := preload("res://tests/support/observer_transcript_probe.gd")
const SCENARIOS := "res://tests/fixtures/formation/"
const VIEW := "BattleView/ReferenceFrame/"
const STRIKER := "a:striker"
const MEDIC := "a:medic"
const BREAKER := "a:breaker"
const RESERVE := "a:reserve"
const LEFT := "e:left"
const BOSS := "e:boss"
const RIGHT := "e:right"
const SPLASH := "formation_splash"
const TRAINER := "e:trainer"
const TraceExport := preload("res://tests/support/battle_trace_export.gd")

var _trace: RefCounted
var _revealed: Array[Dictionary] = []
var _mode := "normal"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var save_dir := ""
	var scenario := "enemy_gap"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--save-dir="):
			save_dir = ProjectSettings.globalize_path(argument.trim_prefix("--save-dir=")).simplify_path()
		elif argument.begins_with("--scenario="):
			scenario = argument.trim_prefix("--scenario=")
		elif argument.begins_with("--mode="):
			_mode = argument.trim_prefix("--mode=")
	var default_dir := ProjectSettings.globalize_path("res://saves").simplify_path().trim_suffix("/")
	if not _require(save_dir.is_absolute_path() and save_dir.trim_suffix("/").to_lower() != default_dir.to_lower()
			and ProfileSaveStore.new().read_latest(save_dir)["status"] == "new", "Use a fresh absolute test save"):
		return
	if not _require(scenario in ["enemy_gap", "ally_gap", "last_chance"] and _mode in ["normal", "skip", "without_observer_window"]
			and (scenario == "enemy_gap" or _mode == "normal"), "Use a supported room scenario and playback mode"):
		return
	_trace = TraceExport.new("formation_" + scenario + "_" + _mode)
	Engine.time_scale = 6.0
	create_timer(40.0, true, false, true).timeout.connect(func(): _require(false, "Room test timed out"))
	if not _require(change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) == OK, "Load lobby"):
		return
	await scene_changed
	_press(current_scene, "Layout/Main/Body/RightMenu/Map")
	await scene_changed
	var location := current_scene.get_node("%TestBattle") as BattleLocation
	location.encounter_path = SCENARIOS + scenario + ".tres"
	var original_paths := {}
	if scenario == "enemy_gap":
		for definition_path: String in ["Ally/莉薇娅/character.tres", "Enemies/瓦尔克/enemy.tres"]:
			var definition := load("res://10_Content/Characters/" + definition_path) as CharacterDefinition
			original_paths[definition] = definition.combat_path
			definition.combat_path = SCENARIOS + ("striker.tres" if definition.id == "striker" else "covering_boss.tres")
	root.child_entered_tree.connect(_observe_room)
	location.pressed.emit()
	for definition: CharacterDefinition in original_paths:
		definition.combat_path = original_paths[definition]
	if not await _wait(func(): return current_scene is BattleRoom and _ally_window(current_scene, 1), "Enter room from map"):
		return
	root.child_entered_tree.disconnect(_observe_room)
	var room := current_scene as BattleRoom
	var playback: BattlePlayback = room.get_node("BattleView").get("_playback")
	playback.fact_revealed.connect(func(fact: Dictionary, _caption: String):
		_revealed.append({"fact": fact, "enemy_seats": playback.frame["enemy_seats"].duplicate(),
			"flash": playback.flash}))
	var success := false
	match scenario:
		"enemy_gap": success = await _enemy_gap(room, playback)
		"ally_gap": success = await _ally_gap(room)
		"last_chance": success = await _last_chance(room)
	if not success:
		return
	var path := OS.get_environment(TraceExport.OUTPUT_ENV)
	if not path.is_empty() and not _require(_trace.write(path) == OK, "Write exported room and ObserverWindow inputs"):
		return
	print("PASS battle room formation: " + scenario + " (" + _mode + ")")
	quit(0)


func _enemy_gap(room: BattleRoom, playback: BattlePlayback) -> bool:
	var session: BattleSession = room.get("_session")
	_press(room, VIEW + "CrewCards/Card3")
	_press(room, VIEW + "ShotControls/Skill1")
	_press(room, VIEW + "ShotControls/Skill1")
	var update: BattleUpdate = room.get("_pending_playback")
	if not _require(update != null, "Player confirms the selected left enemy through the scene"):
		return false
	var hits := _splash_hits(update.facts)
	var changes := update.facts.filter(func(fact): return fact["kind"] == "formation_changed")
	if not _require(hits.map(func(fact): return fact["recipient"]) == [LEFT, BOSS, RIGHT]
			and hits.map(func(fact): return fact["requested_target"]) == [LEFT, LEFT, RIGHT]
			and hits.all(func(fact): return fact["selected_target"] == LEFT)
			and hits[1]["guard_share"] and hits[1]["hp"] == 0 and hits[0]["damage_id"] == hits[1]["damage_id"]
			and hits[2]["damage_id"] != hits[1]["damage_id"] and changes.size() == 1
			and changes[0]["damage_id"] == hits[1]["damage_id"] and changes[0]["enemy_seats"] == [LEFT, RIGHT]
			and hits[1]["fact_sequence"] < changes[0]["fact_sequence"] and changes[0]["fact_sequence"] < hits[2]["fact_sequence"],
			"Cover kills the middle enemy before the same splash hits the new neighbor"):
		return false
	if _mode == "skip":
		_press(room, VIEW + "TableControls/SkipPlayback")
	if not await _wait(func(): return _ally_window(room, 1), "Finish the compacting action"):
		return false
	if _mode != "skip":
		var lethal := _revealed.filter(func(row): return row["fact"] == hits[1])
		var side_hit := _revealed.filter(func(row): return row["fact"] == hits[2])
		if not _require(lethal.size() == 1 and lethal[0]["enemy_seats"] == [LEFT, BOSS, RIGHT] and lethal[0]["flash"] == BOSS
				and side_hit.size() == 1 and side_hit[0]["enemy_seats"] == [LEFT, RIGHT] and side_hit[0]["flash"] == RIGHT,
				"Render the lethal flash in the old seat and the side hit in the new seat"):
			return false
	var enemy_two := room.get_node(VIEW + "FieldUnits/Enemy2") as Button
	if not _require(playback.frame["enemy_seats"] == [LEFT, RIGHT] and enemy_two.tooltip_text == session.checkpoint()["units"][RIGHT]["name"],
			"The third enemy appears in the compacted second seat"):
		return false
	_press(room, VIEW + "CrewCards/Card1")
	_press(room, VIEW + "ShotControls/Skill1")
	_press(room, VIEW + "FieldUnits/Enemy2")
	var targeting: PlayerTargetSelection = room.get_node("BattleView").get("_targeting")
	if not _require(targeting.target == RIGHT, "Clicking the compacted slot selects its currently shown unit ID"):
		return false
	_press(room, VIEW + "ShotControls/Skill1")
	var followup: BattleUpdate = room.get("_pending_playback")
	if not _require(followup != null and followup.facts.any(func(fact):
		return fact["kind"] == "hit" and fact["selected_target"] == RIGHT and fact["recipient"] == RIGHT),
		"The confirmed scene click reaches the published hit"):
		return false
	if not await _wait(func(): return _ally_window(room, 1), "Settle the follow-up hit"):
		return false
	return _observer_window_has(room, changes[0]["damage_id"], "formation_changed")


func _ally_gap(room: BattleRoom) -> bool:
	var session: BattleSession = room.get("_session")
	if not await _spend_regular_actions(room):
		return false
	if not await _wait(func(): return _playing_sweep(room), "Wait for the ordinary AI group attack"):
		return false
	var before: BattleUpdate = room.get("_pending_playback")
	var defeats := before.facts.filter(func(fact): return fact["kind"] == "unit_defeated")
	if not _require(before.state["allies"][1] == BREAKER and before.state["units"][BREAKER]["hp"] == 0
			and defeats.size() == 1 and defeats[0]["recipient"] == BREAKER
			and BattleFormation.splash_neighbors(before.state, MEDIC).is_empty()
			and BattleFormation.living(before.state, "ally") == [MEDIC, STRIKER, "a:guard"],
			"The sweep defeats only the second ally and the hole stops adjacency at the first seat"):
		return false
	var playback: BattlePlayback = room.get_node("BattleView").get("_playback")
	if not await _wait(func(): return room.get("_pending_playback") == before and playback.frame["units"][BREAKER]["hp"] == 0,
			"Show the fallen second seat before the player clicks it"):
		return false
	_press(room, VIEW + "FieldUnits/Ally2")
	if not _require(BattleInsertionState.insertion_reserved(session.checkpoint(), "replacement")
			and session.checkpoint()["allies"][1] == BREAKER, "Book replacement in the selected hole during playback"):
		return false
	if not await _wait(func(): return _ally_window(room, 3), "Return to the ally round after the reserved entry"):
		return false
	var table := session.checkpoint()
	if not _require(table["allies"] == [MEDIC, RESERVE, STRIKER, "a:guard"] and table["reserve"].is_empty()
			and BattleFormation.splash_neighbors(table, MEDIC) == [RESERVE],
			"The replacement fills the fallen seat and restores its adjacency to the first seat"):
		return false
	if not await _spend_regular_actions(room) or not await _wait(func(): return _playing_sweep(room),
			"Return to the ordinary AI for a second group attack"):
		return false
	var after: BattleUpdate = room.get("_pending_playback")
	var hits := after.facts.filter(func(fact): return fact["kind"] == "hit" and fact.get("skill") == "paired_wave")
	var recipients := hits.map(func(fact): return fact["recipient"])
	if not _require(recipients.size() == 8 and recipients.count(RESERVE) == 2 and BREAKER not in recipients,
			"The next two waves each include the replacement exactly once"):
		return false
	var reserve_hit: Dictionary = hits[recipients.find(RESERVE)]
	return _observer_window_has(room, reserve_hit["damage_id"], "damage_finished")


func _last_chance(room: BattleRoom) -> bool:
	var session: BattleSession = room.get("_session")
	if not await _spend_regular_actions(room):
		return false
	if not await _wait(func(): return session.current_opportunity().kind == "last_chance",
			"Pause after the squad is defeated with the reserve still waiting"):
		return false
	var window := session.current_opportunity()
	if not _require(window.replacement_choices == [MEDIC, BREAKER, STRIKER, "a:guard"],
			"Offer one last choice among all four original seats"):
		return false
	_press(room, VIEW + "FieldUnits/Ally2")
	if not await _wait(func(): return room.get("_pending_playback") == null and session.checkpoint()["allies"][1] == RESERVE,
			"Use the final replacement choice on the second seat"):
		return false
	var table := session.checkpoint()
	return _require(table["reserve"].is_empty() and BattleFormation.living(table, "ally") == [RESERVE]
			and session.current_opportunity().kind != "last_chance",
			"Resume the fight with the sole surviving replacement in the chosen seat")


func _spend_regular_actions(room: BattleRoom) -> bool:
	var session: BattleSession = room.get("_session")
	var entry: BattleEntry = room.get("_entry")
	var actors := session.current_opportunity().actors
	for index in actors.size():
		var actor: String = actors[index]
		var unit: Dictionary = session.checkpoint()["units"][actor]
		var skill := entry.catalog.unit(unit["definition"]).skill_id("skill_1")
		room._intent_requested(BattleIntent.action(session.current_opportunity(), actor, skill, TRAINER), "formation_room_fixture")
		if index + 1 < actors.size() and not await _wait(func(): return _ally_window(room, 1), "Advance through ally actions"):
			return false
	return true


func _splash_hits(facts: Array) -> Array:
	return facts.filter(func(fact): return fact["kind"] == "hit" and fact.get("skill") == SPLASH)


func _playing_sweep(room: BattleRoom) -> bool:
	var update: BattleUpdate = room.get("_pending_playback")
	return update != null and update.facts.any(func(fact):
		return fact["kind"] == "hit" and fact.get("source") == TRAINER and fact.get("skill") == "paired_wave")


func _ally_window(room: BattleRoom, round_number: int) -> bool:
	var session: BattleSession = room.get("_session")
	if session == null or room.get("_pending_playback") != null:
		return false
	var window := session.current_opportunity()
	return window != null and window.kind == "action" and window.side == "ally" and session.checkpoint()["round"] >= round_number


func _observer_window_has(room: BattleRoom, damage_id: String, kind: String) -> bool:
	if _mode == "without_observer_window":
		return room.get_node_or_null("ObserverWindow") == null
	_press(room, VIEW + "TableControls/ObserverWindow")
	var observer_window := room.get_node("ObserverWindow") as ObserverWindow
	var found := ObserverProbe.find(observer_window, func(row): return row.kind == kind and row.damage_id == damage_id)
	return _require(observer_window.visible and not found.is_empty() and damage_id in ObserverProbe.reveal(observer_window, found),
		"The settlement transcript expands the matching formation change and damage identity")


func _observe_room(child: Node) -> void:
	if child is BattleRoom:
		if _mode == "without_observer_window":
			child.observer_window_enabled = false
		child.command_resolved.connect(_trace.record_step)
		child.records_observed.connect(_trace.record_room_records)


func _press(parent: Node, path: String) -> void:
	var button := parent.get_node(path) as Button
	button.pressed.emit()


func _wait(condition: Callable, description: String) -> bool:
	var deadline := Time.get_ticks_msec() + 7000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return _require(condition.call(), description)


func _require(passed: bool, reason: String) -> bool:
	if not passed:
		push_error("FAIL battle room formation: " + reason)
		quit(1)
	return passed
