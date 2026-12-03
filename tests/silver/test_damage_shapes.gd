extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 1] Verify skill damage shapes against live formation and transactional RNG
## @GenChain: [Room-local skills and prepared combatants] -> (run real skill effects or submit through BattleSession) -> [Issued target order, applied shares and rollback assertions]
## @GenUnit: Return: Regressions for splash, group and bounce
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
const FOURTH := "e:fourth"


func test_splash_keeps_the_defeated_anchors_two_sides() -> void:
	var run := _candidate()
	if run == null:
		return
	run.table["enemies"].append(FOURTH)
	var right: Dictionary = run.table["units"][RIGHT]
	run.table["units"][FOURTH] = right.duplicate(true).merged({"id": FOURTH}, true)
	run.table["units"][BOSS]["hp"] = 1
	var splash := _splash_skill()
	_execute(run, splash, BOSS)
	var hits := _hits(run)
	assert_eq(hits.map(func(row): return row["requested_target"]), [BOSS, LEFT, RIGHT])
	assert_eq(hits.map(func(row): return row["selected_target"]), [BOSS, BOSS, BOSS])
	assert_eq(hits.map(func(row): return row["base_damage"]), [100, 25, 25])
	assert_eq(hits.map(func(row): return row["base_pose_damage"]), [4, 1, 1])
	var picked := _trace(run.input_record.trace, "effect_splash_neighbors")
	assert_eq(picked.map(func(row): return row["details"]["seats"]), [[LEFT, RIGHT, FOURTH]])
	assert_eq(picked.map(func(row): return row["details"]["neighbors"]), [[LEFT, RIGHT]])
	var finishes := _trace(run.input_record.trace, "damage_finished")
	if finishes.size() == 3 and picked.size() == 1:
		assert_true(finishes[0]["sequence"] < picked[0]["sequence"] and picked[0]["sequence"] < finishes[1]["sequence"])
	assert_eq(run.table["enemies"], [LEFT, BOSS, RIGHT, FOURTH], "Original order still carries the defeated anchor")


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


func test_group_attacks_the_primary_first_then_includes_its_living_guardian() -> void:
	var run := _candidate()
	if run == null:
		return
	var skill := Fixture.damage_skill("test_shape_group", 1, 30, 2)
	skill.effects[0].distribution = BattleOperationSpec.Distribution.GROUP

	Fixture.mount(run, BOSS, LEFT, run.catalog.power("guard_cover"))
	_execute(run, skill, BOSS)
	var hits := _hits(run)
	assert_eq(hits.map(func(row): return row["requested_target"]), [BOSS, BOSS, LEFT, RIGHT])
	assert_eq(hits.map(func(row): return row["recipient"]), [BOSS, LEFT, LEFT, RIGHT])
	assert_eq(hits.map(func(row): return row["hit"]), [1, 1, 2, 3])
	var ids := hits.map(func(row): return row["damage_id"])
	if ids.size() == 4:
		assert_eq(ids[0], ids[1])
		assert_ne(ids[1], ids[2])
		assert_ne(ids[2], ids[3])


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


func test_bounce_stops_after_its_only_target_is_defeated() -> void:
	var run := _candidate()
	if run == null:
		return
	run.table["units"][LEFT]["hp"] = 0
	run.table["units"][RIGHT]["hp"] = 0
	run.table["units"][BOSS]["hp"] = 1
	var before: int = run.table["rng"]
	var skill := Fixture.damage_skill("test_shape_bounce_no_survivor", 4, 10)
	skill.effects[0].distribution = BattleOperationSpec.Distribution.BOUNCE
	skill.effects[0].bounce_count = skill.effects[0].segments - 1
	skill.effects[0].segments = 1
	_execute(run, skill, BOSS)
	assert_eq(_hits(run).map(func(row): return row["requested_target"]), [BOSS])
	var selections := _trace(run.input_record.trace, "effect_target")
	assert_eq(selections.map(func(row): return row["details"]["candidates"]), [[BOSS], []])
	if selections.size() == 2:
		assert_eq(selections[1]["details"]["reason"], "target_unavailable")
	assert_eq(run.table["rng"], before, "Zero candidates consume no draw")


func test_bounce_rollback_keeps_the_draws_reproducible() -> void:
	var input := _entry()
	if input == null:
		return
	var skill := Fixture.damage_skill("test_shape_bounce_retry", 4, 0)
	skill.effects[0].distribution = BattleOperationSpec.Distribution.BOUNCE
	skill.effects[0].bounce_count = skill.effects[0].segments - 1
	skill.effects[0].segments = 1
	skill.energy_cost = 2
	Fixture.equip(input.catalog, input.catalog.unit("striker"), skill)
	var invalid := Fixture.damage_skill("test_bounce_retry_invalid", 1, 0)
	var reject := Fixture.operation("request_action", "event.source", {}, invalid)
	var requests: Array[BattleOperationSpec] = []
	requests.resize(Ctx_ResolutionLimits.MAX_WORK + 1)
	requests.fill(reject)
	var burst := Fixture.reaction("test_bounce_retry_burst", "action_finished", "source",
		[{"left": "event.skill", "compare": "eq", "right": skill.id}], requests)
	Fixture.give_reaction(input.catalog, input.catalog.unit("striker"), burst)
	var built := BattleBuildInitialState.build(input.party, "damage_shapes_retry", input.catalog, input.modifiers)
	assert_eq(built["error"], "")
	if not String(built["error"]).is_empty():
		return
	var session := BattleSession.new(built["state"], input.catalog)
	var opened := session.begin()
	assert_eq(opened.error, "")
	if not opened.error.is_empty():
		return
	var before := session.checkpoint()
	var failed := session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, skill.id, BOSS))
	var failed_draws := _draws(failed)
	assert_eq(failed.status, "rolled_back")
	assert_eq(failed_draws.size(), 3)
	assert_eq(session.checkpoint(), before)
	burst.operations = [reject]
	var retried := session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, skill.id, BOSS))
	assert_eq(retried.error, "")
	assert_eq(_draws(retried), failed_draws, "Retry observes the same candidate sequence and RNG draws")
	assert_ne(session.checkpoint()["rng"], before["rng"])
	assert_eq(session.checkpoint()["units"][STRIKER]["energy"], before["units"][STRIKER]["energy"] - 2)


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

	skill.effects[0].arguments.merge({"splash_power_percent": 25, "splash_pose_damage": 1})
	return skill


func _execute(run: BattleCandidate, skill: BattleSkill, target: String) -> void:
	run.catalog.add_skill(skill)
	assert_eq(run.catalog.validation_error(), "")
	run.begin_action({"kind": "shot", "actor": STRIKER, "skill": skill.id, "selected_target": target})
	FlowManager_CastSkill.effects(run, skill)


func _hits(run: BattleCandidate) -> Array[Dictionary]:
	return run.input_record.facts.filter(func(row): return row["kind"] == "hit")


func _draws(update: BattleUpdate) -> Array:
	var draws := _trace(update.trace, "effect_target").filter(func(row): return row["details"].has("rng_after"))
	return draws.map(func(row): return row["details"])


func _trace(rows: Array[Dictionary], kind: String) -> Array[Dictionary]:
	return rows.filter(func(row): return row["kind"] == kind)
