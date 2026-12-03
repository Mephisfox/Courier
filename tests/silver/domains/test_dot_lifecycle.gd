extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 2] Verify Power refresh, per-source layers and exact-instance expiry at personal Prepare
## @GenChain: [Room-local Power definitions and candidate mounts] -> (advance regular and inserted turns through production boundaries) -> [Instance and clock assertions]
## @GenUnit: Return: Assertions for per-source layers, expiry and refresh protection
## @Invariant: Authority: Power lifetime regressions | LegalPath: Use the normal catalog, Prepare stage and damage pipeline | Never: Mutate shared Content or World saves
## @TestTier: silver
## @TestBasis: BattleRoom Resolution 完整重写计划.md

const Fixture := preload("res://tests/support/battle_test_content.gd")
const DEFAULTS := "res://10_Content/NewGame/defaults.tres"
const ENCOUNTER := "res://10_Content/Battle/Encounters/regular.tres"
const STRIKER := "a:striker"
const GUARD := "a:guard"
const BOSS := "e:boss"


func test_poison_stacks_share_one_clock_per_source() -> void:
	var run := _candidate()
	if run == null:
		return
	var poison := _poison(run)
	Fixture.mount(run, BOSS, STRIKER, poison)
	var stacked: Dictionary = Fixture.mount(run, BOSS, STRIKER, poison).after
	var capped: Dictionary = Fixture.mount(run, BOSS, STRIKER, poison).after
	var second: Dictionary = Fixture.mount(run, BOSS, GUARD, poison).after
	var powers: Dictionary = run.table.units[BOSS].powers
	assert_eq(powers.size(), 2)
	assert_eq(stacked.layers, 2)
	assert_eq(capped.layers, 2)
	assert_eq(second.layers, 1)
	BattleTurnState.start_inserted(run.table, BOSS)
	Progress_Turn.open(run)
	assert_eq(powers[capped.power_key].remaining_duration, 2)
	assert_eq(powers[second.power_key].remaining_duration, 2)
	run.table.insert_turns.pop_back()
	_regular_prepare(run)
	assert_eq(run.failure, "")
	assert_eq(powers[capped.power_key].remaining_duration, 1)
	assert_eq(powers[second.power_key].remaining_duration, 1)
	_regular_prepare(run)
	assert_true(powers.is_empty())


func test_prepare_refresh_preserves_new_instance_and_duration() -> void:
	var run := _candidate()
	if run == null:
		return
	var poison := _poison(run)
	var previous: Dictionary = Fixture.mount(run, BOSS, BOSS, poison).after
	_mount_on_prepare(run, poison, BOSS)
	_regular_prepare(run)
	var powers: Dictionary = run.table.units[BOSS].powers
	var refreshed: Dictionary = powers[previous.power_key]
	assert_ne(refreshed.instance_id, previous.instance_id)
	assert_eq(refreshed.layers, 2)
	assert_eq(refreshed.remaining_duration, 2)
	_regular_prepare(run)
	assert_eq(run.failure, "")
	assert_eq(powers[previous.power_key].remaining_duration, 1)


func test_duration_only_power_replaces_same_name_and_resets_clock() -> void:
	var run := _candidate()
	var power := BattlePowerDefinition.new()
	power.id = "short_guard"
	power.display_name = power.id
	power.duration_clock = "turn_prepare"
	power.duration = 2
	var first: Dictionary = Fixture.mount(run, BOSS, STRIKER, power).after
	_regular_prepare(run)
	assert_eq(run.table.units[BOSS].powers[first.power_key].remaining_duration, 1)
	var second: Dictionary = Fixture.mount(run, BOSS, GUARD, power).after
	assert_eq(run.table.units[BOSS].powers.size(), 1)
	assert_eq(second.power_key, first.power_key)
	assert_ne(second.instance_id, first.instance_id)
	assert_eq(second.remaining_duration, 2)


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


func _mount_on_prepare(run: BattleCandidate, poison: BattlePowerDefinition, responder := STRIKER) -> void:
	var mount := Fixture.on_event("test_lifecycle_mount", "turn_started", "field",
		[{"left": "event.actor", "compare": "eq", "right": BOSS}],
		Fixture.operation("apply_power", "event.actor", {}, poison))
	mount.once_per = "round"
	var rule := BattlePowerDefinition.new()
	rule.id = "test_lifecycle_application"
	rule.display_name = "Prepare application"
	rule.operations = [mount]
	run.catalog.add_power(rule)
	assert_eq(run.catalog.validation_error(), "")
	Fixture.mount(run, responder, STRIKER, rule)


func _regular_prepare(run: BattleCandidate) -> void:
	BattleTurnState.schedule_regular(run.table, BOSS)
	BattleTurnState.activate_actor(run.table, BOSS)
	Progress_Turn.open(run)
