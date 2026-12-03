extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 1] Verify mounted DoT scheduling and exact-instance expiry at personal Prepare
## @GenChain: [Room-local Power definitions and candidate mounts] -> (run regular and inserted Prepare through the shared turn damage batch) -> [Damage, provenance and duration assertions]
## @GenUnit: Return: Assertions for per-source damage, snapshot admission and refresh protection
## @Invariant: Authority: DoT boundary regressions | LegalPath: Use the normal catalog, Prepare stage and damage pipeline | Never: Mutate shared Content or World saves
## @TestTier: silver
## @TestBasis: BattleRoom 解析器重写方案.md

const Fixture := preload("res://tests/support/battle_test_content.gd")
const DEFAULTS := "res://10_Content/NewGame/defaults.tres"
const ENCOUNTER := "res://10_Content/Battle/Encounters/regular.tres"
const STRIKER := "a:striker"
const GUARD := "a:guard"
const BOSS := "e:boss"


func test_each_source_settles_its_own_poison_then_advances_its_clock() -> void:
	var run := _candidate()
	if run == null:
		return
	var poison := _poison(run)
	run.table["units"][GUARD]["base_attack"] = 300
	Fixture.mount(run, BOSS, STRIKER, poison)
	var stacked := Fixture.mount(run, BOSS, STRIKER, poison)["after"] as Dictionary
	var second := Fixture.mount(run, BOSS, GUARD, poison)["after"] as Dictionary
	var cover := Fixture.mount(run, BOSS, "e:left", run.catalog.power("guard_cover"))
	assert_eq(run.catalog.validation_error(), "")
	BattleTurnState.start_inserted(run.table, BOSS)
	Progress_Turn.open(run)
	assert_true(_trace(run, "turn_damage_request_enqueued").is_empty(), "Inserted Prepare keeps the regular clock")
	run.table["insert_turns"].pop_back()
	_regular_prepare(run)
	assert_eq(run.failure, "")
	var queued := _trace(run, "turn_damage_request_enqueued")
	var prepared := _trace(run, "damage_inputs_prepared")
	var finished := _trace(run, "damage_finished")
	var clocks := _trace(run, "power_duration")
	var hits := run.input_record.facts.filter(func(row): return row["kind"] == "hit")
	assert_eq(queued.size(), 2)
	assert_eq(prepared.map(func(row): return row["details"]["base_damage"]), [20, 30])
	assert_eq(hits.map(func(row): return row["source"]), [STRIKER, GUARD])
	assert_eq(hits.map(func(row): return row["actual_damage"]), [20, 30])
	assert_eq(hits.map(func(row): return row["actual_pose_damage"]), [0, 0])
	assert_eq(hits.map(func(row): return row["confirms_hit"]), [false, false])
	assert_eq(hits.map(func(row): return row["turn_id"]), [BattleTurnState.turn_id(run.table), BattleTurnState.turn_id(run.table)])
	assert_eq(finished.map(func(row): return row["request_id"]), queued.map(func(row): return row["details"]["request_id"]))
	assert_eq(clocks.map(func(row): return row["details"]["power_instance_id"]), [stacked["instance_id"], second["instance_id"]])
	if finished.size() == 2 and clocks.size() == 2:
		assert_true(finished[0]["sequence"] < clocks[0]["sequence"] and finished[1]["sequence"] < clocks[0]["sequence"])
		assert_true(finished[1]["sequence"] < clocks[1]["sequence"])
	var powers: Dictionary = run.table["units"][BOSS]["powers"]
	assert_eq(powers[stacked["power_key"]]["remaining_duration"], 1)
	assert_eq(powers[second["power_key"]]["remaining_duration"], 1)
	assert_eq(powers[cover["key"]], cover["after"], "Non-contact damage leaves the guard layer in place")


func test_prepare_mount_waits_until_the_next_regular_prepare() -> void:
	var run := _candidate()
	if run == null:
		return
	var poison := _poison(run)
	_mount_on_prepare(run, poison)
	_regular_prepare(run)
	assert_eq(run.failure, "")
	var key := BattlePowerInstance.key(poison, BOSS, STRIKER)
	var powers: Dictionary = run.table["units"][BOSS]["powers"]
	assert_eq(powers.get(key, {}).get("remaining_duration"), 2)
	assert_true(_trace(run, "turn_damage_request_enqueued").is_empty())
	assert_true(_trace(run, "power_duration").is_empty())
	assert_eq(run.table["units"][BOSS]["hp"], 500)
	_regular_prepare(run)
	assert_eq(run.failure, "")
	assert_eq(run.table["units"][BOSS]["hp"], 490)
	assert_eq(powers.get(key, {}).get("remaining_duration"), 1)
	_regular_prepare(run)
	assert_eq(run.failure, "")
	assert_eq(run.table["units"][BOSS]["hp"], 480)
	assert_false(powers.has(key), "The second tick expires the mount")


func test_prepare_refresh_keeps_an_enqueued_tick_and_the_new_duration() -> void:
	var run := _candidate()
	if run == null:
		return
	var poison := _poison(run)
	_mount_on_prepare(run, poison, 1)
	var previous := Fixture.mount(run, BOSS, STRIKER, poison)["after"] as Dictionary
	_regular_prepare(run)
	assert_eq(run.failure, "")
	var powers: Dictionary = run.table["units"][BOSS]["powers"]
	var key: String = previous["power_key"]
	var refreshed: Dictionary = powers.get(key, {})
	assert_ne(refreshed.get("instance_id"), previous["instance_id"])
	assert_eq(refreshed.get("layers"), 2)
	assert_eq(refreshed.get("remaining_duration"), 2)
	assert_eq(run.table["units"][BOSS]["hp"], 490, "The old request retains its captured one-layer percentage")
	assert_true(_trace(run, "power_duration").is_empty(), "The old request cannot decrement the new instance")
	var finished := _trace(run, "damage_finished")
	assert_eq(finished.map(func(row): return row["request_operation_source"]["power_instance_id"]), [previous["instance_id"]])
	_regular_prepare(run)
	assert_eq(run.failure, "")
	assert_eq(run.table["units"][BOSS]["hp"], 470)
	assert_eq(powers.get(key, {}).get("remaining_duration"), 1)
	var clocks := _trace(run, "power_duration")
	assert_eq(clocks.map(func(row): return row["details"]["power_instance_id"]), [refreshed.get("instance_id")])


func test_refresh_before_poison_response_skips_the_departed_candidate() -> void:
	var run := _candidate()
	if run == null:
		return
	var poison := _poison(run)
	_mount_on_prepare(run, poison, -1)
	var original := Fixture.mount(run, BOSS, STRIKER, poison)["after"] as Dictionary
	_regular_prepare(run)
	assert_eq(run.failure, "")
	assert_true(_trace(run, "turn_damage_request_enqueued").is_empty())
	assert_true(_trace(run, "reaction_ineligible").any(func(row):
		return row.details.power_instance_id == original.instance_id and row.details.reason == "power_no_longer_active"))
	var refreshed: Dictionary = run.table.units[BOSS].powers[original.power_key]
	assert_eq(refreshed.remaining_duration, 2)
	assert_eq(run.table.units[BOSS].hp, 500)
	_regular_prepare(run)
	assert_eq(run.table.units[BOSS].hp, 480)
	assert_eq(refreshed.remaining_duration, 1)


func _candidate() -> BattleCandidate:
	var defaults := load(DEFAULTS) as NewGameDefaults
	var paths := defaults.party.map(func(character: CharacterDefinition): return character.resource_path)
	var prepared := BattlePrepareRoom.prepare("dot_lifecycle", ENCOUNTER, {"party": paths})
	assert_eq(prepared["error"], "", "Load a normal room for the DoT probes")
	var entry := prepared["entry"] as BattleEntry
	if entry == null:
		return null
	var run := Fixture.candidate(entry.initial, entry.catalog)
	BattleRoundState.begin_round(run.table)
	BattleRoundState.begin_round(run.table)
	run.table["units"][STRIKER]["base_attack"] = 100
	run.table["units"][BOSS].merge({"hp": 500, "max_hp": 500, "energy": 0, "base_defense": 0}, true)
	return run


func _poison(run: BattleCandidate) -> BattlePowerDefinition:
	var poison := load("res://tests/fixtures/energy_power/poison.tres").duplicate(true) as BattlePowerDefinition
	poison.id = "test_lifecycle_poison"
	poison.max_layers = 2
	run.catalog.add_power(poison)
	return poison


func _mount_on_prepare(run: BattleCandidate, poison: BattlePowerDefinition, priority: int = 0) -> void:
	var mount := Fixture.reaction("test_lifecycle_mount", "turn_started", "field",
		[{"left": "event.actor", "compare": "eq", "right": BOSS}],
		[Fixture.operation("apply_power", "event.actor", {}, poison)])
	mount.once_per = "round"
	mount.priority = priority
	var rule := BattlePowerDefinition.new()
	rule.id = "test_lifecycle_application"
	rule.display_name = "Prepare application"
	rule.reactions = [mount]
	run.catalog.add_power(rule)
	assert_eq(run.catalog.validation_error(), "")
	Fixture.mount(run, STRIKER, STRIKER, rule)


func _regular_prepare(run: BattleCandidate) -> void:
	BattleTurnState.schedule_regular(run.table, BOSS)
	BattleTurnState.activate_actor(run.table, BOSS)
	Progress_Turn.open(run)


func _trace(run: BattleCandidate, kind: String) -> Array[Dictionary]:
	return run.input_record.trace.filter(func(row): return row["kind"] == kind)
