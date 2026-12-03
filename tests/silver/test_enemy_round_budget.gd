extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 2] Verify an enemy's published budget across regular turns and rejected attempts
## @GenChain: [Authored budget fixture] -> (drive ordinary, automatically inserted and failed actions) -> [Committed budget, legality and trace assertions]
## @GenUnit: Return: Flat GUT assertions for next Round budget publication and spending
## @Invariant: Authority: Test expectations | LegalPath: Use the Session and a test-local Catalog | Never: Write production content
## @TestTier: silver
## @TestBasis: Battle 精力与 Power 治理方案.md

const ENCOUNTER := "res://tests/fixtures/enemy_budget/encounter.tres"
const DEFAULTS := "res://10_Content/NewGame/defaults.tres"
const Fixture := preload("res://tests/support/battle_test_content.gd")
const BOSS := "e:boss"
const FORTY := "test_budget_forty"
const EIGHTY := "test_budget_eighty"
const FREE := "test_budget_free"


func test_two_forty_cost_actions_share_one_eighty_budget() -> void:
	var input := _prepare()
	if input == null:
		return
	var session := _open(input)
	if session == null:
		return
	assert_eq(_budget(session), {"round_id": BattleRoundState.id_for(session.checkpoint(), 2), "limit": 80, "spent": 0})
	if not _end_ally_round(session, input.catalog):
		return
	var turn_ids: Array[String] = []
	for expected_spent in [40, 80]:
		var intent := session.next_enemy_intent()
		if not _check(intent != null and intent.actor == BOSS and intent.skill == FORTY, "Boss selects the 40-cost skill"):
			return
		turn_ids.append(intent.turn_id)
		var update := session.submit(intent)
		if not _check(update.error.is_empty(), update.error):
			return
		assert_eq(_budget(session)["spent"], expected_spent)
		assert_eq(_trace(update, "enemy_budget_spent")[0]["details"],
			_budget(session).merged({"actor": BOSS, "actual_cost": 40, "spent_before": expected_spent - 40}))
		var playback_id := session.current_opportunity().playback_id
		if not _check(_complete(session).error.is_empty(), "Finish the paid action"):
			return
		var before := session.checkpoint()
		assert_false(session.complete_playback(playback_id).error.is_empty())
		assert_eq(session.checkpoint(), before, "A duplicate playback signal cannot charge the budget")
	assert_ne(turn_ids[0], turn_ids[1])
	assert_eq(session.checkpoint()["units"][BOSS]["energy"], 120, "Each regular Turn Finish restored 40")
	while session.current_opportunity().side == "enemy":
		if not _check(session.submit(session.next_enemy_intent()).error.is_empty(), "Complete the remaining regular enemy actions"):
			return
		if not _check(_complete(session).error.is_empty(), "Complete enemy playback"):
			return
	assert_eq(_budget(session), {"round_id": BattleRoundState.id_for(session.checkpoint(), 4), "limit": 80, "spent": 0})


func test_eighty_once_forces_free_choice_even_with_energy_remaining() -> void:
	var input := _prepare()
	if input == null:
		return
	var boss := input.catalog.unit("boss")
	var costly := Fixture.damage_skill(EIGHTY, 1, 0)
	costly.skill_type = "skill_2"
	costly.energy_cost = 80
	Fixture.equip(input.catalog, boss, costly)
	var session := _open(input)
	if session == null or not _end_ally_round(session, input.catalog):
		return
	var intent := session.next_enemy_intent()
	if not _check(intent != null and intent.skill == EIGHTY, "Boss chooses the whole budget in one skill"):
		return
	if not _check(session.submit(intent).error.is_empty() and _complete(session).error.is_empty(), "Finish the 80-cost skill"):
		return
	assert_eq(_budget(session)["spent"], 80)
	var state_before := session.checkpoint()
	assert_eq(state_before["units"][BOSS]["energy"], 80)
	var fallback := session.next_enemy_intent()
	if not _check(fallback != null and fallback.actor == BOSS and fallback.skill == FREE, "Extra regular Turn can still use a free skill"):
		return
	var over_budget := BattleIntent.action(session.current_opportunity(), BOSS, EIGHTY, fallback.selected_target, "enemy_ai")
	var rejected := session.submit(over_budget)
	assert_false(rejected.error.is_empty())
	assert_eq(_trace(rejected, "action_checked")[0]["details"]["reason"], "enemy_budget_exceeded")
	assert_eq(session.checkpoint(), state_before, "Rejected skill cannot spend budget or RNG")
	assert_eq(session.next_enemy_intent().to_dictionary(), fallback.to_dictionary())
	assert_eq(session.submit(fallback).error, "")
	assert_eq(_budget(session)["spent"], 80)


func test_pressure_keeps_the_published_ceiling_and_limits_legal_choices() -> void:
	var input := _prepare()
	if input == null:
		return
	var attacker := input.catalog.unit(input.party[0])
	if not _check(attacker != null, "First ally is available"):
		return
	var pressure := BattleSkill.new()
	pressure.id = "test_budget_pressure"
	pressure.display_name = "预算压力"
	pressure.effects = [Fixture.operation("change_energy", "action.selected_target", {"amount": -95})]
	Fixture.equip(input.catalog, attacker, pressure)
	var session := _open(input)
	if session == null or not _end_ally_round(session, input.catalog, BOSS):
		return
	assert_eq(session.checkpoint()["units"][BOSS]["energy"], 25)
	assert_eq(_budget(session)["limit"], 80)
	var chosen := session.next_enemy_intent()
	if not _check(chosen != null and chosen.actor == BOSS and chosen.skill == FREE, "Energy pressure disqualifies the paid skill"):
		return
	assert_eq(session.submit(chosen).error, "")
	assert_eq(_budget(session)["spent"], 0)


func test_surcharged_skill_uses_the_same_final_cost_for_ai_and_payment() -> void:
	for surcharge: int in [10, 40]:
		var input := _prepare()
		if input == null:
			return
		var affordable := surcharge == 10
		var boss := input.catalog.unit("boss")
		if not affordable:
			boss.enemy_policy = boss.enemy_policy.duplicate() as BattleEnemyPolicy
			boss.enemy_policy.regular_energy_budget = 75
		var fee := BattlePowerDefinition.new()
		fee.id = "test_budget_surcharge"
		fee.display_name = fee.id
		fee.use_scope = "action"
		fee.uses = 1
		fee.values = {SkillActionValidator.SKILL_2_SURCHARGE: surcharge}
		Fixture.give_power(input.catalog, input.catalog.unit("boss"), fee)
		var session := _open(input)
		if session == null or not _end_ally_round(session, input.catalog):
			return
		var intent := session.next_enemy_intent()
		if not _check(intent != null and intent.skill == (FORTY if affordable else FREE), "AI checks budget against final cost"):
			return
		if not affordable:
			var denied := BattleIntent.action(session.current_opportunity(), BOSS, FORTY, intent.selected_target, "enemy_ai")
			var check: Dictionary = _trace(session.submit(denied), "action_checked")[0]["details"]
			assert_eq(check["reason"], "enemy_budget_exceeded")
			assert_eq(check["payment"]["energy"], 80)
		if not _check(session.submit(intent).error.is_empty(), "Accept the AI's legal option"):
			return
		assert_eq(_budget(session)["spent"], 50 if affordable else 0)


func test_failed_candidate_records_proposed_spend_without_publishing_it() -> void:
	var input := _prepare()
	if input == null:
		return
	var boss := input.catalog.unit("boss")
	var looping := Fixture.damage_skill("test_budget_loop", 1, 0)
	for triggering_skill in [FORTY, looping.id]:
		var reaction := Fixture.reaction("test_budget_retry_" + triggering_skill, "action_finished", "source",
			[{"left": "event.skill", "compare": "eq", "right": triggering_skill}],
			[Fixture.operation("request_action", "event.selected_target", {}, looping)])
		Fixture.give_reaction(input.catalog, boss, reaction)
	var session := _open(input)
	if session == null or not _end_ally_round(session, input.catalog):
		return
	var snapshot := session.checkpoint()
	for attempt in range(2):
		var rejected := session.submit(session.next_enemy_intent())
		assert_eq(rejected.status, "rolled_back")
		var payments := _trace(rejected, "enemy_budget_spent")
		if not _check(payments.size() == 1, "Only the regular skill has candidate budget spend on attempt %d" % attempt):
			return
		assert_eq(payments[0]["details"]["spent"], 40)
		assert_eq(session.checkpoint(), snapshot)


func _prepare() -> BattleEntry:
	var defaults := load(DEFAULTS) as NewGameDefaults
	var paths := defaults.party.map(func(character: CharacterDefinition): return character.resource_path)
	var prepared := BattlePrepareRoom.prepare("enemy_budget_contract", ENCOUNTER, {"party": paths})
	return prepared["entry"] if _check(prepared["error"].is_empty(), prepared["error"]) else null


func _open(input: BattleEntry) -> BattleSession:
	var prepared := BattleBuildInitialState.build(input.party, "enemy_budget_contract", input.catalog, input.modifiers)
	if not _check(prepared["error"].is_empty(), prepared["error"]):
		return null
	var state: Dictionary = prepared["state"]
	var session := BattleSession.new(state, input.catalog)
	var result := session.begin()
	return session if _check(result.error.is_empty(), result.error) else null


func _end_ally_round(session: BattleSession, catalog: BattleCatalog, pressured: String = "") -> bool:
	var state := session.checkpoint()
	for actor: String in session.current_opportunity().actors:
		var unit := catalog.unit(state["units"][actor]["definition"])
		var target := pressured if unit.skill_id("skill_1") == "test_budget_pressure" else "e:left"
		var living := BattleFormation.living(session.checkpoint(), "enemy")
		var intent := BattleIntent.action(session.current_opportunity(), actor, unit.skill_id("skill_1"), target if target in living else living[0])
		var result := session.submit(intent)
		if not _check(result.error.is_empty(), result.error):
			return false
		var completed := _complete(session)
		if not _check(completed.error.is_empty(), completed.error):
			return false
	return _check(session.current_opportunity().side == "enemy", "Reach enemy action from ordinary ally actions")


func _complete(session: BattleSession) -> BattleUpdate:
	return session.complete_playback(session.current_opportunity().playback_id)


func _budget(session: BattleSession) -> Dictionary:
	return session.checkpoint()["units"][BOSS]["enemy_round_budget"]


func _trace(update: BattleUpdate, kind: String) -> Array[Dictionary]:
	return update.trace.filter(func(record): return record["kind"] == kind)


func _check(passed: bool, description: String) -> bool:
	assert_true(passed, description)
	return passed
