extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 1] Verify splash and bounce selection against live formation
## @GenChain: [Room-local skills and prepared combatants] -> (run real skill effects or submit through BattleSession) -> [Issued target order, applied shares and rollback assertions]
## @GenUnit: Return: Recipients and RNG state for splash and bounce
## @Invariant: Authority: Shape sampling and rollback observations | LegalPath: Run through the action effect and damage pipeline | Never: Mutate production resources or World saves
## @TestTier: silver
## @TestBasis: Battle 目标与站位治理方案.md

const Fixture := preload("res://tests/support/battle_test_content.gd")
const DEFAULTS := "res://10_Content/NewGame/defaults.tres"
const ENCOUNTER := "res://10_Content/Battle/Encounters/regular.tres"
const STRIKER := "a:striker"
const LEFT := "e:left"
const BOSS := "e:boss"
const RIGHT := "e:right"


func test_splash_uses_the_neighbor_exposed_by_main_hit_guard_defeat() -> void:
	var run := _candidate()
	if run == null:
		return
	run.table["units"][BOSS]["hp"] = 1
	Fixture.mount(run, LEFT, BOSS, run.catalog.power("guard_cover"))
	_execute(run, _splash_skill(), LEFT)
	var hits := _hits(run)
	assert_eq(hits.map(func(row): return row["selected_target"]), [LEFT, LEFT, LEFT])
	assert_eq(hits.map(func(row): return row["requested_target"]), [LEFT, LEFT, RIGHT])
	assert_eq(hits.map(func(row): return row["recipient"]), [LEFT, BOSS, RIGHT])
	assert_eq(hits.map(func(row): return row["guard_share"]), [false, true, false])
	assert_eq(run.table["units"][BOSS]["hp"], 0)
	var picked := _trace(run.input_record.trace, "effect_splash_neighbors")
	assert_eq(picked.map(func(row): return row["details"]["neighbors"]), [[RIGHT]])


func test_bounce_samples_survivors_and_repeats_the_last_opponent() -> void:
	var run := _candidate()
	if run == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.state = run.table["rng"]
	var initial_rng := rng.state
	var remaining := [BOSS, RIGHT]
	var second: String = remaining[rng.randi_range(0, remaining.size() - 1)]
	var survivor: String = RIGHT if second == BOSS else BOSS
	run.table["units"][LEFT]["hp"] = 1
	run.table["units"][second]["hp"] = 1
	var skill := Fixture.damage_skill("test_shape_bounce", 4, 10)
	skill.effects[0].distribution = BattleOperationSpec.Distribution.BOUNCE
	skill.effects[0].bounce_count = skill.effects[0].segments - 1
	skill.effects[0].segments = 1
	_execute(run, skill, LEFT)
	var hits := _hits(run)
	assert_eq(hits.map(func(row): return row["requested_target"]), [LEFT, second, survivor, survivor])
	assert_eq(hits.map(func(row): return row["selected_target"]), [LEFT, LEFT, LEFT, LEFT])
	var selections := _trace(run.input_record.trace, "effect_target")
	assert_eq(selections.map(func(row): return row["details"]["candidates"]), [[LEFT], remaining, [survivor], [survivor]])
	if selections.size() == 4:
		assert_eq(selections[1]["details"]["rng_before"], initial_rng)
		assert_eq(selections[1]["details"]["rng_after"], rng.state)
		assert_eq(selections[2]["details"]["rng_before"], rng.state)
		assert_eq(selections[2]["details"]["rng_after"], rng.state)
	assert_eq(run.table["rng"], rng.state, "Only the draw with multiple candidates advances RNG")


func _entry() -> BattleEntry:
	var defaults := load(DEFAULTS) as NewGameDefaults
	var paths := defaults.party.map(func(character: CharacterDefinition): return character.resource_path)
	var prepared := BattlePrepareRoom.prepare("test_damage_shapes", ENCOUNTER, {"party": paths})
	assert_eq(prepared["error"], "")
	return prepared["entry"]


func _candidate() -> BattleCandidate:
	var input := _entry()
	if input == null:
		return null
	var run := Fixture.candidate(input.initial, input.catalog)
	BattleRoundState.begin_round(run.table)
	run.table["units"][STRIKER]["base_attack"] = 100
	for id: String in run.table["enemies"]:
		run.table["units"][id].merge({"hp": 500, "max_hp": 500, "energy": 10, "base_defense": 0}, true)
	return run


func _splash_skill() -> BattleSkill:
	var skill := Fixture.damage_skill("test_shape_splash", 1, 100, 4)
	skill.effects[0].distribution = BattleOperationSpec.Distribution.SPLASH

	(skill.effects[0] as OpDealDamage).splash_power_percent = 25
	(skill.effects[0] as OpDealDamage).splash_pose_damage = 1
	return skill


func _execute(run: BattleCandidate, skill: BattleSkill, target: String) -> void:
	run.catalog.add_skill(skill)
	assert_eq(run.catalog.validation_error(), "")
	run.begin_action({"kind": "shot", "actor": STRIKER, "skill": skill.id, "selected_target": target})
	run.execution.settle(run, FlowManager_CastSkill.effects_task(run, skill))


func _hits(run: BattleCandidate) -> Array[Dictionary]:
	return run.input_record.facts.filter(func(row): return row["kind"] == "hit")


func _trace(rows: Array[Dictionary], kind: String) -> Array[Dictionary]:
	return rows.filter(func(row): return row["kind"] == kind)
