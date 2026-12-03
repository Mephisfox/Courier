extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 14] Verify damage allocation, per-source layers and recipient formulas
## @GenChain: [Authored encounters and deterministic intents] -> (run operations and inspect handoffs) -> [Allocation results]
## @GenUnit: Return: Recorded Flat GUT assertions
## @Invariant: Authority: Core behavior assertions | LegalPath: Read production content and create isolated sessions | Never: Write the player archive
## @TestTier: silver
## @TestBasis: BattleRoom Resolution 完整重写计划.md

const ENCOUNTER_PATH := "res://10_Content/Battle/Encounters/GuardDemo/guard_demo.tres"
const STARTER_PATH := "res://10_Content/NewGame/defaults.tres"
const GUARD := "a:guard"
const STRIKER := "a:striker"
const MEDIC := "a:medic"
const BOSS := "e:boss"
const Fixture := preload("res://tests/support/battle_test_content.gd")

var _catalog: BattleCatalog
var _starting_party: Array


func suite_setup() -> bool:
	var defaults := load(STARTER_PATH) as NewGameDefaults
	var paths := defaults.party.map(func(character: CharacterDefinition): return character.resource_path)
	var prepared := BattlePrepareRoom.prepare("test_battle", ENCOUNTER_PATH, {"party": paths})
	var input := prepared["entry"] as BattleEntry
	if input == null:
		return false
	_catalog = input.catalog
	_starting_party = input.party
	return true


func test_invalid_guard_providers_keep_their_layers() -> void:
	for reason: String in ["self_guard", "provider_defeated_or_missing", "provider_off_field", "provider_other_side"]:
		var run := _damage_candidate()
		Fixture.mount(run, STRIKER, STRIKER if reason == "self_guard" else GUARD, run.catalog.power("guard_cover"))
		match reason:
			"provider_defeated_or_missing": run.table["units"][GUARD]["hp"] = 0
			"provider_off_field": run.table["allies"].erase(GUARD)
			"provider_other_side": run.table["units"][GUARD]["side"] = "enemy"
		_run_probe_damage(run, STRIKER, 18, 1)
		var rejected := _trace({"trace": run.input_record.trace}, "damage_share_rejected", "", 1)
		if _check(rejected.size() == 1, "One live proposal is rejected with " + reason):
			_check(rejected[0]["details"]["reason"] == reason, "Trace the provider eligibility read")
		_check(run.table["units"][STRIKER]["powers"].values()[0]["layers"] == 1
			and _damage_hits(run).size() == 1 and _damage_hits(run)[0]["recipient"] == STRIKER,
			"Rejected proposal leaves the layer and both damage channels with the target")


func test_guard_layer_is_spent_before_the_next_hit_even_if_provider_survives() -> void:
	var run := _damage_candidate()
	_apply_guard(run, STRIKER)
	_run_probe_damage(run, STRIKER, 18, 1)
	_run_probe_damage(run, STRIKER, 18, 2)
	var hits := _damage_hits(run)
	if _check(hits.size() == 3, "One guard share across two damage IDs"):
		_check(hits.map(func(fact): return fact["recipient"]) == [STRIKER, GUARD, STRIKER]
			and hits[1]["hp"] > 0 and hits[2]["base_damage"] == 18, "Second hit belongs entirely to the original target with its guardian alive")


func test_same_guard_definition_keeps_separate_sources_and_spends_each_layer() -> void:
	var run := _damage_candidate()
	var cover := run.catalog.power("guard_cover")
	var first := Fixture.mount(run, STRIKER, GUARD, cover)
	var second := Fixture.mount(run, STRIKER, MEDIC, cover)
	var refresh := Fixture.mount(run, STRIKER, GUARD, cover)
	var powers: Dictionary = run.table["units"][STRIKER]["powers"]
	assert_eq(powers.size(), 2)
	assert_eq(refresh["key"], first["key"])
	assert_ne(refresh["after"]["instance_id"], first["after"]["instance_id"])
	assert_eq(powers[second["key"]], second["after"])
	_run_probe_damage(run, STRIKER, 50, 1, 4)
	var hits := _damage_hits(run)
	assert_eq(hits.map(func(fact): return fact["recipient"]), [GUARD, MEDIC])
	assert_eq(hits.map(func(fact): return fact["power_definition"]), [cover.id, cover.id])
	assert_eq(hits.map(func(fact): return fact["share_power_instance_id"]),
		[refresh["after"]["instance_id"], second["after"]["instance_id"]])
	assert_eq(hits.map(func(fact): return fact["base_damage"]), [25, 25])
	assert_true(powers.is_empty())


func test_damage_shares_use_each_recipient_defense() -> void:
	var run := _damage_candidate()
	var striker: Dictionary = run.table["units"][STRIKER]
	var guard: Dictionary = run.table["units"][GUARD]
	striker["energy"] = 0
	guard["energy"] = 0
	striker["base_defense"] = 0
	guard["base_defense"] = 100
	guard["powers"] = {}
	_apply_guard(run, STRIKER)
	_run_probe_damage(run, STRIKER, 60, 1)
	var hits := _damage_hits(run)
	var reads := _trace({"trace": run.input_record.trace}, "damage_formula_inputs", "", 1)
	if not _check(hits.size() == 2 and reads.size() == 2, "Read one defense input per awarded damage share"):
		return
	assert_eq(hits.map(func(fact): return fact["base_damage"]), [30, 30])
	assert_eq(hits.map(func(fact): return fact["actual_damage"]), [30, 15])
	assert_eq(reads.map(func(row): return row["details"]["effective_defense"]), [0, 100])
	assert_eq(reads.map(func(row): return row["details"]["share_id"]), hits.map(func(fact): return fact["share_id"]))


func test_collect_shares_and_finish_every_energy_debit_before_the_first_life_formula() -> void:
	var run := _damage_candidate()
	var first := run.catalog.power("guard_cover")
	var second := first.duplicate(true) as BattlePowerDefinition
	second.id = "seventy_five"
	(second.operations[0] as OpShareDamage).percent = 75
	Fixture.mount(run, STRIKER, GUARD, first)
	Fixture.mount(run, STRIKER, MEDIC, second)
	_run_probe_damage(run, STRIKER, 7, 1, 4)
	var hits := _damage_hits(run)
	assert_eq(hits.map(func(f): return f.recipient), [GUARD, MEDIC])
	assert_eq(hits.map(func(f): return f.base_damage), [3, 4])
	assert_eq(hits.map(func(f): return f.base_pose_damage), [2, 2])
	assert_true(run.table.units[STRIKER].powers.is_empty())
	if hits.size() != 2:
		return
	var id: String = hits[0].damage_id
	var debit := run.input_record.trace.filter(func(row): return row.kind == "energy_damage_written" and row.details.damage_id == id)
	var life := run.input_record.trace.filter(func(row): return row.kind == "damage_formula_inputs" and row.details.damage_id == id)
	var awarded := hits.map(func(f): return f.share_id)
	assert_eq(debit.map(func(row): return row.details.share_id), awarded)
	assert_eq(life.map(func(row): return row.details.share_id), awarded)
	if debit.size() == 2 and life.size() == 2:
		assert_true(debit.back().sequence < life.front().sequence,
			"Last energy debit must precede the first life formula of the same hit")


func test_adopted_zero_share_spends_its_instance() -> void:
	var run := _damage_candidate()
	var tiny := run.catalog.power("guard_cover").duplicate(true) as BattlePowerDefinition
	tiny.id = "one_percent"
	(tiny.operations[0] as OpShareDamage).percent = 1
	Fixture.mount(run, STRIKER, GUARD, tiny)
	_run_probe_damage(run, STRIKER, 1, 1, 1)
	var split := _damage_hits(run)
	assert_eq(split.map(func(f): return f.recipient), [STRIKER, GUARD])
	assert_eq(split.map(func(f): return f.base_damage), [1, 0])
	assert_eq(split.map(func(f): return f.base_pose_damage), [1, 0])
	assert_true(run.table.units[STRIKER].powers.is_empty())


func _damage_candidate(catalog: BattleCatalog = null) -> BattleCandidate:
	if catalog == null:
		catalog = _catalog
	var initial: Dictionary = BattleBuildInitialState.build(_starting_party, "guard-damage-probe", catalog)["state"]
	initial["units"][GUARD]["hp"] = initial["units"][GUARD]["max_hp"]
	var run := Fixture.candidate(initial, catalog)
	run.execution.settle(run, FlowManager_PowerLifecycle.starting_task(run))
	return run


func _apply_guard(run: BattleCandidate, holder: String) -> void:
	Fixture.mount(run, holder, GUARD, run.catalog.power("guard_cover"))


func _run_probe_damage(run: BattleCandidate, target: String, percent: int, index: int, pose: int = 0) -> void:
	run.table["units"][BOSS]["base_attack"] = 100
	var selected_target := run.action.selected_target if run.action != null else ""
	var request := DD_Request.new(BOSS, target, percent, pose, true, "guard_damage_probe", index, selected_target)
	Fixture.damage(run, request)


func _damage_hits(run: BattleCandidate) -> Array[Dictionary]:
	return run.input_record.facts.filter(func(fact): return fact["kind"] == "hit")


func _trace(outcome: Dictionary, kind: String, event: String, hit_index: int, reaction_id: String = "") -> Array:
	return outcome["trace"].filter(func(entry):
		return entry["kind"] == kind and entry["event"] == event and entry["hit_index"] == hit_index \
			and (reaction_id.is_empty() or entry["operation_source"].get("reaction_id", entry["details"].get("reaction_id")) == reaction_id))


func _check(passed: bool, description: String) -> bool:
	assert_true(passed, description)
	return passed
