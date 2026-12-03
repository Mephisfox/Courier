extends SceneTree
## @GenDomain: [tests][Combat][Acceptance][Rev: 2] Exercise the published and spent enemy budget in the live BattleRoom
## @GenChain: [Isolated profile and authored encounter] -> (enter from map and submit ordinary actions) -> [Committed HUD and budget trace]
## @GenUnit: Return: Headless acceptance exit code | SafeOverflow: Bound scene and playback waits
## @Invariant: Authority: Room acceptance assertions | LegalPath: Use live scenes and an explicit test save | Never: Touch the default save directory

const ENCOUNTER := "res://tests/fixtures/enemy_budget/encounter.tres"
const VIEW := "BattleView/ReferenceFrame/"
const BOSS := "e:boss"
const BattleTraceExport := preload("res://tests/support/battle_trace_export.gd")

var _trace := BattleTraceExport.new("battle_room_enemy_budget")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var save_dir := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--save-dir="):
			save_dir = ProjectSettings.globalize_path(argument.trim_prefix("--save-dir=")).simplify_path()
	var default_dir := ProjectSettings.globalize_path("res://saves").simplify_path().trim_suffix("/")
	if not _require(save_dir.is_absolute_path() and save_dir.trim_suffix("/").to_lower() != default_dir.to_lower()
			and ProfileSaveStore.new().read_latest(save_dir)["status"] == "new", "Use a new independent absolute --save-dir"):
		return
	Engine.time_scale = 8.0
	create_timer(25.0, true, false, true).timeout.connect(func(): _require(false, "Scene test timed out"))
	if not _require(change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) == OK, "Load the lobby"):
		return
	await scene_changed
	var map_button := current_scene.get_node("Layout/Main/Body/RightMenu/Map") as Button
	map_button.pressed.emit()
	await scene_changed
	var location := current_scene.get_node("%TestBattle") as BattleLocation
	location.encounter_path = ENCOUNTER
	root.child_entered_tree.connect(_observe_room)
	location.pressed.emit()
	if not await _wait(func(): return current_scene is BattleRoom and _at_ally_window(current_scene, 1), "Enter the fixture through the live map"):
		return
	root.child_entered_tree.disconnect(_observe_room)
	var room := current_scene as BattleRoom
	var session: BattleSession = room.get("_session")
	var published := session.checkpoint()
	var round_id := BattleRoundState.id_for(published, 2)
	var meters := room.get_node(VIEW + "FieldUnits/Enemy2/EnemyMeters")
	var label := meters.get_node("EnergyBudget") as Label
	var cells := meters.get_node("Energy").get_children()
	if not _require(label.is_visible_in_tree() and label.text == "下轮耗精上限 80",
			"Published boss budget is visible on the BattleView"):
		return
	if not _require(cells.size() == 3 and cells.all(func(cell: ProgressBar): return cell.max_value == 40 and cell.value == 40),
			"The authored 120/40 energy configuration displays three 40-point cells"):
		return
	var entry: BattleEntry = room.get("_entry")
	for actor: String in session.current_opportunity().actors:
		var state := session.checkpoint()
		var definition := entry.catalog.unit(state["units"][actor]["definition"])
		var target := "e:left" if BattleUnitState.alive(state, "e:left") else "e:right"
		if not BattleUnitState.alive(state, target):
			target = BOSS
		var before := session.step()
		room._intent_requested(BattleIntent.action(session.current_opportunity(), actor, definition.skill_id("skill_1"), target), "budget_room_test")
		if not await _wait(func(): return session.step() > before and _at_ally_window(room, 1), "Resolve %s and advance to the next ally action window" % actor):
			return
	var spends := _boss_records("enemy_budget_spent")
	var recovery := _boss_records("turn_energy_recovery", BOSS, "target")
	if not _require(spends.size() == 2 and recovery.size() == 2, "Boss spends and finishes two ordinary turns"):
		return
	if not _require(spends[0]["turn_id"] != spends[1]["turn_id"], "Each 40-cost skill has its own regular Turn identity"):
		return
	for index in range(2):
		var pay: Dictionary = spends[index]["details"]
		var write: Dictionary = recovery[index]["details"]["energy_write"]
		if not _require(pay["round_id"] == round_id and pay["limit"] == 80 and pay["actual_cost"] == 40
				and pay["spent_before"] == index * 40 and pay["spent"] == (index + 1) * 40 and write["actual"] == 40,
				"Payment, spent budget and personal Finish recovery match the authored values"):
			return
	var next := session.checkpoint()
	var boss_seat := BattleFormation.living(next, "enemy").find(BOSS) + 1
	var next_label := room.get_node(VIEW + "FieldUnits/Enemy%d/EnemyMeters/EnergyBudget" % boss_seat) as Label
	if not _require(next["round"] == 3 and next["units"][BOSS]["energy"] == 120
			and next["units"][BOSS]["enemy_round_budget"] == {"round_id": BattleRoundState.id_for(next, 4), "limit": 80, "spent": 0}
			and next_label.is_visible_in_tree() and next_label.text == "下轮耗精上限 80",
			"Return to an ally window with a refreshed limit and the boss at full energy"):
		return
	var observer_window_button := room.get_node(VIEW + "TableControls/ObserverWindow") as Button
	observer_window_button.pressed.emit()
	var observer_window := room.get_node("ObserverWindow") as ObserverWindow
	var records: Array[Dictionary] = []
	for item: Dictionary in observer_window.timeline_records.items:
		for row: Dictionary in item.rows:
			var record := observer_window.timeline_records.raw_record(item, row)
			if record.kind in ["enemy_budget_published", "enemy_budget_spent"] and record.details.get("actor") == BOSS:
				records.append(record)
	if not _require(observer_window.visible and records.size() == 4 and records[1] == spends[0] and records[2] == spends[1]
			and records[0]["details"]["round_id"] == round_id
			and records[3]["details"]["round_id"] == BattleRoundState.id_for(next, 4),
			"ObserverWindow receives both published limits and both paid records for the boss"):
		return
	var path := OS.get_environment(BattleTraceExport.OUTPUT_ENV)
	if not path.is_empty() and not _require(_trace.write(path) == OK, "Write the requested room trace"):
		return
	print("PASS battle room enemy budget: HUD 80, two charges of 40, two recoveries of 40, next limit 80")
	quit(0)


func _observe_room(child: Node) -> void:
	if child is BattleRoom:
		child.command_resolved.connect(_trace.record_step)
		child.records_observed.connect(_trace.record_room_records)


func _at_ally_window(room: BattleRoom, minimum_round: int) -> bool:
	var session: BattleSession = room.get("_session")
	if room.get("_pending_playback") != null or session == null:
		return false
	var opportunity := session.current_opportunity()
	return opportunity != null and opportunity.kind == "action" and opportunity.side == "ally" \
		and session.checkpoint()["round"] >= minimum_round


func _boss_records(kind: String, boss_id: String = BOSS, actor_field: String = "actor") -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for step: Dictionary in _trace.steps:
		for record: Dictionary in step["result"]["trace"]:
			if record["kind"] == kind and record["details"].get(actor_field) == boss_id:
				found.append(record)
	return found


func _wait(condition: Callable, description: String) -> bool:
	var deadline := Time.get_ticks_msec() + 9000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return _require(condition.call(), description)


func _require(passed: bool, reason: String) -> bool:
	if not passed:
		push_error("FAIL battle room enemy budget: " + reason)
		quit(1)
	return passed
