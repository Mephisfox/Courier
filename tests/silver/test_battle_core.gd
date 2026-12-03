extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 14] Verify requested targets, damage inputs, response order, payment and reserve settlement
## @GenChain: [Authored encounters and deterministic intents] -> (run operations and inspect handoffs) -> [Battle regression results and optional traces]
## @GenUnit: Return: Recorded Flat GUT assertions
## @Invariant: Authority: Core behavior assertions | LegalPath: Read production content and create isolated sessions | Never: Write the player archive
## @TestTier: silver
## @TestBasis: Battle OperationModel 治理方案.md and the live room lifecycle

const ObserverProbe := preload("res://tests/support/observer_transcript_probe.gd")
const ENCOUNTER_PATH := "res://10_Content/Battle/Encounters/GuardDemo/guard_demo.tres"
const STARTER_PATH := "res://10_Content/NewGame/defaults.tres"
const GUARD := "a:guard"
const STRIKER := "a:striker"
const RESERVE := "a:reserve"
const MEDIC := "a:medic"
const BOSS := "e:boss"
const Fixture := preload("res://tests/support/battle_test_content.gd")
const BattleTraceExport := preload("res://tests/support/battle_trace_export.gd")
const ENTRY_RULE := "reserve_entry_request_probe"
const ENTRY_SKILL := "reserve_entry_energy_probe"

var _catalog: BattleCatalog
var _starting_party: Array
var _trace_export: BattleTraceExport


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


func after_each() -> void:
	if _trace_export != null:
		var path := OS.get_environment(BattleTraceExport.OUTPUT_ENV)
		assert_eq(_trace_export.write(path), OK, "Write the requested battle trace to %s" % path)
		_trace_export = null


func test_pending_damage_has_no_mutable_event_and_mitigation_uses_producer_fields() -> void:
	var rule := Fixture.reaction("illegal", "before_damage_share_apply", "target", [],
		[Fixture.operation("change_energy", "power.holder", {"amount": 1})])
	assert_false(Validate_PowerResponse.validation_error(rule).is_empty())
	var plate := _catalog.power("guard_plate").duplicate() as BattlePowerDefinition
	var catalog := _catalog.duplicate() as BattleCatalog
	catalog.powers = _catalog.powers.duplicate()
	catalog.powers[catalog.powers.find(_catalog.power(plate.id))] = plate
	assert_eq(catalog.validation_error(), "")
	plate.values = {"damage_taken_percent": {"value": 80, "conditions": [
		{"left": "event.actual_damage", "compare": "gt", "right": 0}]}}
	assert_false(catalog.validation_error().is_empty(), "Actual HP loss has not happened at the formula read")


func test_damage_formula_orders_unit_contributions_before_action_contributions() -> void:
	var run := _damage_candidate()
	run.table["units"][STRIKER]["energy"] = 0
	run.begin_action({"kind": "enemy", "actor": BOSS, "skill": "formula_order_probe", "selected_target": STRIKER})
	for input in [["middle", 50], ["first", 90], ["action", 200]]:
		var power := BattlePowerDefinition.new()
		power.id = input[0]
		power.display_name = power.id
		power.values = {Hook_DamageTaken.TAKEN_PERCENT: input[1]}
		if power.id == "action":
			power.ownership = "action"
			Fixture.mount(run, STRIKER, BOSS, power, true)
		else:
			Fixture.mount(run, STRIKER, BOSS, power)
	_run_probe_damage(run, STRIKER, 3, 1)
	var calculated := _trace({"trace": run.input_record.trace}, "damage_calculated", "", 1)
	if not _check(calculated.size() == 1, "One formula reads the three Power contributions"):
		return
	var modifiers: Array = calculated[0]["details"]["modifiers"]
	assert_eq(modifiers.map(func(row): return row["power_definition"]), ["first", "middle", "action"])
	assert_eq(modifiers.map(func(row): return row["before"]), [3, 2, 1])
	assert_eq(modifiers.map(func(row): return row["after"]), [2, 1, 2])


func test_formula_contribution_rounding_uses_declared_order_independently_of_attachment() -> void:
	for order in [[90, 50], [50, 90]]:
		var run := _damage_candidate()
		run.table["units"][STRIKER]["energy"] = 0
		for percent: int in order:
			var power := BattlePowerDefinition.new()
			power.id = "a90" if percent == 90 else "b50"
			power.display_name = power.id
			power.values = {Hook_DamageTaken.TAKEN_PERCENT: percent}
			Fixture.mount(run, STRIKER, STRIKER, power)
		_run_probe_damage(run, STRIKER, 3, 1)
		var writes := _trace({"trace": run.input_record.trace}, "damage_calculated", "", 1)
		var factors: Array = writes[0]["details"]["modifiers"]
		assert_eq(factors.map(func(row): return row["before"]), [3, 2])
		assert_eq(factors.map(func(row): return row["after"]), [2, 1])
		assert_eq(_damage_hits(run)[0]["actual_damage"], 1)


func test_skill_2_surcharge_is_paid_once_and_clears_before_dispatching_extra_actions() -> void:
	var catalog := _catalog.duplicate() as BattleCatalog
	catalog.units = _catalog.units.duplicate()
	catalog.skills = _catalog.skills.duplicate()
	catalog.powers = _catalog.powers.duplicate()

	var striker := _catalog.unit("striker").duplicate() as BattleUnitDefinition
	striker.starting_powers = striker.starting_powers.duplicate()
	catalog.units[catalog.units.find(_catalog.unit("striker"))] = striker
	var skill := Fixture.damage_skill("surcharge_probe", 1, 1)
	skill.energy_cost = 20
	skill.skill_type = "skill_2"
	Fixture.equip(catalog, striker, skill)
	var surcharge := BattlePowerDefinition.new()
	surcharge.id = "surcharge_probe_power"
	surcharge.display_name = surcharge.id
	surcharge.use_scope = "action"
	surcharge.uses = 1
	surcharge.values = {SkillActionValidator.SKILL_2_SURCHARGE: 10}
	Fixture.give_power(catalog, striker, surcharge)
	var followup := BattleEventReaction.new()
	followup.id = "surcharge_followup"
	followup.display_name = followup.id
	followup.event = "action_finished"
	followup.scope = "source"
	followup.conditions = [{"left": "event.action_kind", "compare": "eq", "right": "shot"}]
	followup.operations = [Fixture.operation("change_energy", "power.holder", {"amount": 20}),
			Fixture.operation("request_action", "event.selected_target", {}, skill)]
	Fixture.give_reaction(catalog, striker, followup)
	for energy in [25, 35]:
		var initial: Dictionary = BattleBuildInitialState.build(_starting_party, "surcharge-probe", catalog)["state"]
		if not _check(not initial.is_empty(), "Validate the configured action surcharge"):
			return
		initial["units"][STRIKER]["energy"] = energy
		var session := BattleSession.new(initial, catalog)
		var opened := session.begin()
		if not _check(opened.error.is_empty(), "Open the action window"):
			return
		var before := session.checkpoint()
		var instance := Fixture.starting_power(before["units"][STRIKER], surcharge.id)
		var preview: Dictionary = opened.player_options[STRIKER]["skill_2"]
		assert_eq(preview["skill_id"], skill.id)
		assert_eq(preview["energy_cost"], 30)
		assert_eq(preview["tooltip"], skill.tooltip(30))
		assert_eq(preview["targets"].is_empty(), energy < 30)
		assert_eq(session.checkpoint(), before, "Preview leaves the surcharge and resources intact")
		var outcome := _submit(session, BattleIntent.action(session.current_opportunity(), STRIKER, skill.id, BOSS))
		var validation := _trace(outcome, "action_checked", "", 0)
		if not _check(validation.size() == 1, "One primary validation"):
			return
		assert_eq(validation[0]["details"]["payment"]["energy"], 30)
		if energy < 30:
			assert_eq(validation[0]["details"]["reason"], "not_enough_resources")
			assert_true(outcome.has("error"))
			assert_eq(session.checkpoint(), before, "Rejection preserves allowance, resources and the one-shot Power")
			continue
		if not _check(outcome.has("state"), "Accept and settle the primary plus follow-up"):
			return
		var paid := _trace(outcome, "action_started", "", 0)
		var consumed := _trace(outcome, "power_use_consumed", "", 0)
		var extra := _trace(outcome, "request_checked", "", 0)
		if not _check(paid.size() == 2 and consumed.size() == 1 and extra.size() == 1, "One payment per action and one Power use"):
			return
		assert_eq(paid[0]["details"]["cost"]["energy"], 30)
		assert_eq(paid[0]["details"]["after"]["energy"], 5)
		assert_eq(consumed[0]["details"]["before"]["instance_id"], instance["instance_id"])
		assert_true(paid[0]["sequence"] < consumed[0]["sequence"] and consumed[0]["sequence"] < extra[0]["sequence"])
		assert_eq(extra[0]["details"]["payment"]["energy"], 20)
		assert_eq(paid[1]["details"]["cost"]["energy"], 20)
		assert_eq(outcome["state"]["units"][STRIKER]["energy"], 5)
		assert_true(Fixture.starting_power(outcome["state"]["units"][STRIKER], surcharge.id).is_empty())


func test_skill_damage_then_group_power_uses_current_living_seats() -> void:
	var catalog := _catalog.duplicate() as BattleCatalog
	catalog.units = _catalog.units.duplicate()
	catalog.skills = _catalog.skills.duplicate()
	catalog.powers = _catalog.powers.duplicate()
	var striker := _catalog.unit("striker").duplicate() as BattleUnitDefinition
	catalog.units[catalog.units.find(_catalog.unit("striker"))] = striker
	var power := BattlePowerDefinition.new()
	power.id = "group_effect_probe_power"
	power.display_name = power.id
	var skill := Fixture.damage_skill("group_effect_probe", 1, 3)
	var group := Fixture.operation("apply_power", "action.actor", {}, power)
	group.distribution = BattleOperationSpec.Distribution.GROUP
	skill.effects.append(group)
	Fixture.equip(catalog, striker, skill)
	assert_false(Validate_SkillEffect.accepts(
		Fixture.operation("restore_health", "action.living_allies", {"power_percent": 1})))
	var initial: Dictionary = BattleBuildInitialState.build(_starting_party, "group-effect-probe", catalog)["state"]
	if not _check(not initial.is_empty(), "Load the skill with a selected enemy and group attachment"):
		return
	initial["units"][GUARD]["hp"] = 0
	var session := BattleSession.new(initial, catalog)
	if not _check(session.begin().error.is_empty(), "Open the action window"):
		return
	var before := session.checkpoint()
	var expected := BattleFormation.living(before, "ally")
	assert_true(expected.size() > 1 and STRIKER in expected and GUARD not in expected and RESERVE not in expected)
	expected.erase(STRIKER)
	expected.push_front(STRIKER)
	var outcome := _submit(session, BattleIntent.action(session.current_opportunity(), STRIKER, skill.id, BOSS))
	if not _check(outcome.has("state"), "Settle both skill effects"):
		return
	var hits := _trace(outcome, "damage_finished", "", 1)
	var group_start := _trace(outcome, "skill_effect_started", "", 0).filter(func(row): return row["details"]["operation"] == "apply_power")
	var grants := _trace(outcome, "effect_target", "", 0).filter(func(row):
		return row["details"]["operation"] == "apply_power" and row["operation_source"]["effect_index"] == 2)
	if not _check(hits.size() == 1 and group_start.size() == 1 and grants.size() == expected.size(),
			"One settled hit, one group selection and one grant per living ally"):
		return
	assert_eq(group_start[0]["details"]["effect_index"], 2)
	assert_eq(group_start[0]["details"]["selected_target"], BOSS)
	assert_eq(grants.map(func(row): return row["details"]["requested_target"]), expected)
	assert_true(hits[0]["sequence"] < group_start[0]["sequence"] and group_start[0]["sequence"] < grants[0]["sequence"])
	var units: Dictionary = outcome["state"]["units"]
	for id in units:
		var key := BattlePowerInstance.key(power, id, STRIKER)
		assert_eq(units[id]["powers"].has(key), id in expected)


func test_sequential_hits() -> void:
	if not OS.get_environment(BattleTraceExport.OUTPUT_ENV).is_empty():
		_trace_export = BattleTraceExport.new("test_sequential_hits", BattleCatalogReport.describe(_catalog))
	var session := _open(_catalog)
	if session == null:
		return
	var guarding := _submit(session, BattleIntent.action(session.current_opportunity(), GUARD, "guard", STRIKER))
	var stale := BattleIntent.action(session.current_opportunity(), GUARD, "single", "e:boss")
	var resumed := _complete_skill(session, guarding)
	_check(resumed.has("state") and GUARD in session.current_opportunity().actors, "Immediate guard preserves the regular action after playback")
	var last := _spend_player_uses(session, _catalog)
	if not _check(last.has("state") and session.checkpoint()["phase"] == "enemy", "Player actions exhaust into the enemy window"):
		return
	var before := session.checkpoint()
	_check(_submit(session, stale).has("error") and session.checkpoint() == before, "Reject stale step without changing the committed table")
	var enemy_intent := session.next_enemy_intent()
	var repeated := session.next_enemy_intent()
	if not _check(enemy_intent != null and repeated != null
			and enemy_intent.to_dictionary() == repeated.to_dictionary() and session.checkpoint() == before,
			"Repeated enemy previews leave the committed table and RNG unchanged"):
		return
	var other_targets := BattleFormation.living(before, "ally").filter(func(unit): return unit != enemy_intent.selected_target)
	var altered := BattleIntent.action(session.current_opportunity(), enemy_intent.actor, enemy_intent.skill,
		other_targets[0], enemy_intent.decision_source)
	var rejected := _submit(session, altered)
	_check(rejected.get("error", "") == "敌方行动已过期" and session.checkpoint() == before,
		"Reject an altered enemy target at the current step without advancing the table or RNG")
	var outcome := _submit(session, enemy_intent)
	if not _check(outcome.has("state"), "Resolve configured opening boss attack"):
		return
	var decision_records: Array = outcome["trace"].filter(func(record): return record["kind"] in ["enemy_intent_selected", "action_checked"])
	_check(decision_records.map(func(record): return record["stage"]) == ["enemy_action_selection", "action_validation"],
		"Record enemy selection before validation in their own phases")
	if not decision_records.is_empty():
		_check(outcome["state"]["rng"] == decision_records[0]["details"]["rng_after"],
			"Accept the RNG state from the validated selection")
	var hit_facts: Array = outcome["facts"].filter(func(fact): return fact["kind"] == "hit")
	assert_false(hit_facts.is_empty(), "The accepted regular skill resolves its authored damage")
	for hit: Dictionary in hit_facts:
		assert_eq(hit["selected_target"], enemy_intent.selected_target, "All hits retain the admitted choice")



func test_guard_power_survives_round_and_refreshes_by_target() -> void:
	var catalog := _catalog.duplicate() as BattleCatalog
	var skills: Array[BattleSkill] = []
	for original in _catalog.skills:
		var skill := original.duplicate() as BattleSkill
		skill.effects = original.effects.duplicate()
		for index in range(skill.effects.size()):
			var spec := original.effects[index]
			if spec.op == "deal_damage":
				var arguments := spec.arguments.duplicate(true)
				arguments.merge({"confirms_hit": false, "power_percent": 0, "pose_damage": 0}, true)
				skill.effects[index] = Fixture.operation(spec.op, spec.target, arguments)
		skills.append(skill)
	catalog.skills = skills
	catalog.units = []
	for original_unit in _catalog.units:
		var unit := original_unit.duplicate() as BattleUnitDefinition
		unit.skills = []
		for equipped in original_unit.skills:
			unit.skills.append(catalog.skill(equipped.id))
		catalog.units.append(unit)
	var encounter := _catalog.encounter.duplicate() as BattleEncounter
	catalog.encounter = encounter
	var session := _open(catalog)
	if session == null:
		return
	var first := _submit(session, BattleIntent.action(session.current_opportunity(), GUARD, "guard", STRIKER))
	if not _check(first.has("state"), "Grant a layer using the real defense action"):
		return
	var power_key := BattlePowerInstance.key(catalog.power("guard_cover"), STRIKER, GUARD)
	var initial: Dictionary = first["state"]["units"][STRIKER]["powers"][power_key]
	var reopened := _complete_skill(session, first)
	_check(reopened["player_options"][GUARD]["defend"]["targets"].is_empty(), "The caster cannot repeat a successful defense in the same personal turn")
	if not _advance_round(session, catalog):
		return
	_check(session.checkpoint()["units"][STRIKER]["powers"][power_key] == initial, "The unspent Power carries across the round boundary")
	var refresh := _submit(session, BattleIntent.action(session.current_opportunity(), GUARD, "guard", STRIKER))
	if not _check(refresh.has("state"), "Next round the caster can replenish the same target"):
		return
	var refreshed: Dictionary = refresh["state"]["units"][STRIKER]["powers"]
	_check(refreshed.size() == 1 and refreshed[power_key]["layers"] == 1
		and refreshed[power_key]["instance_id"] != initial["instance_id"], "Refresh one source and target to exactly one layer")
	_complete_skill(session, refresh)
	if not _advance_round(session, catalog):
		return
	var other := session.submit(BattleIntent.action(session.current_opportunity(), GUARD, "guard", MEDIC)).to_dictionary()
	if not _check(other.has("state"), "Next round the caster can guard a different target"):
		return
	_check(other["state"]["units"][STRIKER]["powers"][power_key] == refreshed[power_key]
		and other["state"]["units"][MEDIC]["powers"][power_key]["holder"] == MEDIC, "Both targets keep their independent Powers")


func test_invalid_guard_providers_keep_their_layers() -> void:
	for reason: String in ["provider_defeated_or_missing", "provider_off_field", "provider_other_side"]:
		var run := _damage_candidate()
		_apply_guard(run, STRIKER)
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


func test_self_defense_allows_finish_but_cannot_share_its_own_damage() -> void:
	var session := _open(_catalog)
	if session == null:
		return
	var defended := _complete_skill(session, _submit(session, BattleIntent.action(session.current_opportunity(), GUARD, "guard", GUARD)))
	if not _check(defended.has("state"), "Defense can target its own actor"):
		return
	assert_true(defended["player_options"][GUARD]["end_turn"])
	var power_key := BattlePowerInstance.key(_catalog.power("guard_cover"), GUARD, GUARD)
	var run := Fixture.candidate(defended["state"], _catalog)
	assert_eq(run.table["units"][GUARD]["powers"][power_key]["layers"], 1)
	_run_probe_damage(run, GUARD, 10, 1, 1)
	var rejected := _trace({"trace": run.input_record.trace}, "damage_share_rejected", "", 1)
	if _check(rejected.size() == 1 and _damage_hits(run).size() == 1, "Retain one direct share"):
		assert_eq(rejected[0]["details"]["reason"], "self_guard")
		assert_false(_damage_hits(run)[0]["guard_share"])
		assert_eq(run.table["units"][GUARD]["powers"][power_key]["layers"], 1)
	var ended := session.submit(BattleIntent.end_turn(session.current_opportunity(), GUARD))
	assert_eq(BattleTurnState.for_actor(ended.state, GUARD)["status"], BattleTurnState.CLOSED)


func test_health_lost_only_delivers_positive_losses_and_mitigation_spends_only_on_change() -> void:
	var run := _damage_candidate()
	_apply_guard(run, STRIKER)
	_run_probe_damage(run, STRIKER, 1, 1, 1)
	var hits := _damage_hits(run)
	assert_eq(hits.size(), 2)
	if hits.size() != 2:
		return
	assert_eq(hits.map(func(hit): return hit["base_damage"]), [1, 0])
	assert_eq(hits.map(func(hit): return hit["base_pose_damage"]), [1, 0])
	assert_eq(hits[1]["actual_damage"], 0)
	assert_true(run.table["units"][STRIKER]["powers"].is_empty(), "Allocation spends the adopted layer")
	var guard: Dictionary = run.table["units"][GUARD]
	assert_false(Fixture.starting_power(guard, "shield").is_empty())
	assert_false(Fixture.starting_power(guard, "guard_plate").is_empty())
	assert_eq(_trace({"trace": run.input_record.trace}, "event", "health_lost", 1).size(), 0)
	_apply_guard(run, STRIKER)
	_run_probe_damage(run, STRIKER, 6, 2)
	assert_eq(_damage_hits(run)[-1]["actual_damage"], 0)
	assert_true(Fixture.starting_power(guard, "guard_plate").is_empty(), "First factor changed one HP to zero")
	assert_false(Fixture.starting_power(guard, "shield").is_empty(), "Second factor read zero and kept its use")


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


func test_health_formula_uses_remain_on_energy_only_damage() -> void:
	var run := _damage_candidate()
	var defense := BattlePowerDefinition.new()
	defense.id = "test_energy_loss_defense"
	defense.display_name = "Pure energy loss defense"
	defense.use_scope = "damage"
	defense.uses = 1
	defense.values = {Ctx_ReadAttributes.DEFENSE_BONUS: 50}
	var mounted := Fixture.mount(run, STRIKER, STRIKER, defense)
	var holder: Dictionary = run.table["units"][STRIKER]
	holder["energy"] = 10
	_run_probe_damage(run, STRIKER, 0, 1)
	_run_probe_damage(run, STRIKER, 0, 2, 1)
	var hits := _damage_hits(run)
	assert_eq(hits.map(func(fact): return fact["actual_damage"]), [0, 0])
	assert_eq(hits.map(func(fact): return fact["actual_pose_damage"]), [0, 1])
	assert_eq(holder["powers"][mounted["key"]]["remaining_uses"], 1)
	_run_probe_damage(run, STRIKER, 90, 3)
	assert_false(holder["powers"].has(mounted["key"]), "A subsequent HP formula uses this contribution")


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


func test_two_hits_emit_share_events_and_one_whole_damage_event_per_hit() -> void:
	var catalog := _catalog.duplicate() as BattleCatalog
	catalog.skills = _catalog.skills.duplicate()
	catalog.powers = _catalog.powers.duplicate()
	var medic_cover := catalog.power("guard_cover").duplicate() as BattlePowerDefinition
	medic_cover.id = "second_cover_probe"
	medic_cover.values = {"guard_share_percent": 75}
	catalog.add_power(medic_cover)
	var recovery := BattlePowerDefinition.new()
	recovery.id = "damage_finish_recovery_probe"
	recovery.display_name = "Damage finish recovery probe"
	var response := Fixture.reaction("recover_per_hit", "damage_finished", "source", [
		{"left": "event.actual_damage", "compare": "gt", "right": 0},
	], [Fixture.operation("change_energy", "power.holder", {"amount": 7})])
	recovery.reactions = [response]
	catalog.add_power(recovery)
	var initial: Dictionary = BattleBuildInitialState.build(_starting_party, "whole-damage-probe", catalog)["state"]
	if not _check(not initial.is_empty(), "Load the two guard definitions and the source's whole-damage response"):
		return
	var run := Fixture.candidate(initial, catalog)
	for member: String in [STRIKER, GUARD, MEDIC]:
		var unit: Dictionary = run.table["units"][member]
		unit["hp"] = 200
		unit["max_hp"] = 200
		unit["base_defense"] = 100 if member == MEDIC else 0
		unit["energy"] = {STRIKER: 10, GUARD: 4, MEDIC: 6}[member]
	run.table["units"][BOSS]["energy"] = 0
	run.table["units"][BOSS]["base_attack"] = 100
	Fixture.mount(run, STRIKER, GUARD, catalog.power("guard_cover"))
	Fixture.mount(run, STRIKER, MEDIC, medic_cover)
	Fixture.mount(run, BOSS, BOSS, recovery)
	var skill := Fixture.damage_skill("whole_damage_two_hits", 2, 100, 10)
	catalog.add_skill(skill)
	run.begin_action({"kind": "enemy", "actor": BOSS, "skill": skill.id, "selected_target": STRIKER})
	FlowManager_CastSkill.effects(run, skill)

	var trace := {"trace": run.input_record.trace}
	var hits := _damage_hits(run)
	if not _check(hits.size() == 3, "The first hit is fully shared and the second returns to the original target"):
		return
	assert_eq(hits.map(func(hit): return hit["recipient"]), [GUARD, MEDIC, STRIKER])
	assert_eq(hits.map(func(hit): return hit["actual_damage"]), [40, 30, 100])
	assert_eq(hits.map(func(hit): return hit["actual_pose_damage"]), [4, 6, 10])
	var hit_ids := [hits[0]["damage_id"], hits[2]["damage_id"]]
	assert_eq(hits[1]["damage_id"], hit_ids[0])
	assert_ne(hit_ids[0], hit_ids[1])
	for index in [1, 2]:
		var calculated := _trace(trace, "damage_calculated", "", index)
		var confirmed := _trace(trace, "event", "hit_confirmed", index)
		var applied := _trace(trace, "event", "health_lost", index)
		var written := _trace(trace, "damage_written", "", index)
		var whole := _trace(trace, "event", "damage_finished", index)
		var recovered := _trace(trace, "operation", "damage_finished", index, response.id)
		var handoff := _trace(trace, "damage_finished", "", index)
		var count := 2 if index == 1 else 1
		if not _check(calculated.size() == count and applied.size() == count and written.size() == count
				and confirmed.size() == 1 and whole.size() == 1 and recovered.size() == 1 and handoff.size() == 1,
				"Each positive-weight share dispatches separately and the whole hit responds exactly once"):
			return
		var share_ids := hits.slice(0, 2).map(func(hit): return hit["share_id"]) if index == 1 else [hits[2]["share_id"]]
		assert_eq(calculated.map(func(row): return row["details"]["share_id"]), share_ids)
		assert_eq(applied.map(func(row): return row["details"]["share_id"]), share_ids)
		assert_eq(whole[0]["damage_id"], hit_ids[index - 1])
		assert_eq(whole[0]["action_id"], run.action.id)
		assert_eq(whole[0]["details"]["share_count"], count)
		assert_eq(whole[0]["details"]["shares"].map(func(share): return share["share_id"]), share_ids)
		assert_eq(confirmed[0]["details"]["requested_target"], STRIKER)
		assert_eq(whole[0]["details"]["requested_target"], STRIKER)
		assert_false(whole[0]["details"].has("recipient") or whole[0]["details"].has("share_id"))
		assert_eq(whole[0]["details"]["actual_damage"], 70 if index == 1 else 100)
		assert_eq(whole[0]["details"]["actual_pose_damage"], 10)
		for recipient in count:
			assert_true(calculated[recipient].sequence < written[recipient].sequence,
				"Each recipient's health pipeline calculates its own loss before writing it")
		assert_true(confirmed[0]["sequence"] < calculated[0]["sequence"]
			and written[-1]["sequence"] < applied[0]["sequence"]
			and applied[-1]["sequence"] < whole[0]["sequence"]
			and whole[0]["sequence"] < recovered[0]["sequence"]
			and recovered[0]["sequence"] < handoff[0]["sequence"])
	assert_eq(run.table["units"][BOSS]["energy"], 14, "The response needs no once-per-damage limit")


func test_sweep_reopens_allocation_per_target_and_dot_bypasses_it() -> void:
	var catalog := _catalog.duplicate() as BattleCatalog
	catalog.skills = _catalog.skills.duplicate()
	var skill := Fixture.damage_skill("sweep_probe", 1, 18)
	skill.effects[0].distribution = BattleOperationSpec.Distribution.GROUP

	catalog.add_skill(skill)
	var run := _damage_candidate(catalog)
	_apply_guard(run, STRIKER)
	_apply_guard(run, MEDIC)
	Fixture.damage(run, DD_Request.for_turn(BOSS, STRIKER, 4))
	var guard_reads := _trace({"trace": run.input_record.trace}, "damage_allocation_base", "", 0)
	_check(run.table["units"][STRIKER]["powers"].size() == 1 and _damage_hits(run).size() == 1
		and guard_reads.is_empty(),
		"DOT writes damage without consulting or consuming guard")
	run.begin_action({"kind": "enemy", "actor": BOSS, "skill": skill.id, "selected_target": STRIKER})
	FlowManager_CastSkill.effects(run, skill)
	var shares := _damage_hits(run).filter(func(fact): return fact["guard_share"])
	if _check(shares.size() == 2, "Sweep spends both holders' independent layers"):
		_check(shares.map(func(fact): return fact["requested_target"]) == [STRIKER, MEDIC]
			and shares[0]["damage_id"] != shares[1]["damage_id"],
			"Each swept target keeps its own damage identity")
	_check(run.table["units"][STRIKER]["powers"].is_empty() and run.table["units"][MEDIC]["powers"].is_empty(),
		"No spent layer is carried out of the sweep")


func test_confirmation_power_can_share_this_hit_once_and_writes_precede_callbacks() -> void:
	var catalog := _catalog.duplicate() as BattleCatalog

	catalog.powers = _catalog.powers.duplicate()
	catalog.units = _catalog.units.duplicate()
	var guard := _catalog.unit("guard").duplicate() as BattleUnitDefinition
	guard.starting_powers = guard.starting_powers.duplicate()
	catalog.units[catalog.units.find(_catalog.unit("guard"))] = guard
	var guard_power := catalog.power("guard_cover").duplicate() as BattlePowerDefinition
	guard_power.id = "stacked_share_probe"
	guard_power.max_layers = 2
	guard_power.stack_layers = true
	var grant := BattleEventReaction.new()
	grant.id = "guard_on_confirm"
	grant.display_name = "Grant guard on confirmation"
	grant.event = "hit_confirmed"
	grant.scope = "field"
	grant.conditions = []
	var mount := Fixture.operation("apply_power", "event.requested_target", {}, guard_power)
	grant.operations = [mount, mount.duplicate()]
	Fixture.give_reaction(catalog, guard, grant)
	var initial: Dictionary = BattleBuildInitialState.build(_starting_party, "confirm-share-probe", catalog)["state"]
	if not _check(not initial.is_empty(), "Validate the confirmed-hit test content"):
		return
	var run := Fixture.candidate(initial, catalog)
	FlowManager_PowerLifecycle.starting_powers(run)
	_run_probe_damage(run, STRIKER, 18, 1)
	var hits := _damage_hits(run)
	if _check(hits.size() == 2, "A Power applied at confirmation shares this hit exactly once"):
		_check(hits[1]["recipient"] == GUARD and hits[1]["base_damage"] == 9
			and hits[1]["power_definition"] == guard_power.id, "Allocation observes the newly applied instance")
	var power_key := BattlePowerInstance.key(guard_power, STRIKER, GUARD)
	var instance: Dictionary = run.table["units"][STRIKER]["powers"].get(power_key, {})
	assert_eq(instance.get("layers"), 1, "Two layers from one instance allocate one share and spend one layer")
	var writes := _trace({"trace": run.input_record.trace}, "damage_written", "", 1)
	var callbacks := _trace({"trace": run.input_record.trace}, "event", "health_lost", 1)
	_check(writes.size() == 2 and callbacks.size() == 2 and writes[1]["sequence"] < callbacks[0]["sequence"],
		"Write both losses before emitting the first actual-damage callback")


func _advance_round(session: BattleSession, catalog: BattleCatalog) -> bool:
	var round_before: int = session.checkpoint()["round"]
	if not _check(_spend_player_uses(session, catalog).has("state"), "Close the player window"):
		return false
	for index in range(3):
		var outcome := _complete_skill(session, _submit(session, session.next_enemy_intent()))
		if not _check(outcome.has("state"), "Settle enemy action %d" % index):
			return false
	return _check(session.checkpoint()["round"] == round_before + 2, "Advance to the next ally Round")


func _damage_candidate(catalog: BattleCatalog = null) -> BattleCandidate:
	if catalog == null:
		catalog = _catalog
	var initial: Dictionary = BattleBuildInitialState.build(_starting_party, "guard-damage-probe", catalog)["state"]
	initial["units"][GUARD]["hp"] = initial["units"][GUARD]["max_hp"]
	var run := Fixture.candidate(initial, catalog)
	FlowManager_PowerLifecycle.starting_powers(run)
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


func test_reserve_entry() -> void:
	var session := _reserve_waiting(_catalog)
	if session == null:
		return
	var replaced := session.submit(BattleIntent.replacement(session.current_opportunity(), GUARD)).to_dictionary()
	if not _check(replaced.has("state"), "Seat the actual reserve into the chosen fallen slot"):
		return
	_check(Fixture.power_count(replaced["state"]["units"][RESERVE], "last_standing") == 0 and replaced["state"]["units"][RESERVE]["charge"] == 100,
		"Consume the reserve set and fill charge on entry")
	_check(_trace(replaced, "operation", "unit_entered", 0, "refill_on_entry").size() == 2,
		"Expose both actual on-entry operations")


func test_reserve_entry_resolves_action_after_energy() -> void:
	var report := BattleTraceExport.new("reserve_entry_resolves_action_after_energy", BattleCatalogReport.describe(_catalog))
	for grant_energy: bool in [true, false]:
		var session := _reserve_waiting(_reserve_request_catalog(grant_energy))
		if session == null:
			return
		var waiting := session.checkpoint()
		var intent := BattleIntent.replacement(session.current_opportunity(), GUARD)
		var result := session.submit(intent).to_dictionary()
		if not _check(result.has("state"), "Publish a settled replacement in both variants"):
			return
		var label := "reserve_entry_action_after_energy" if grant_energy else "reserve_entry_action_before_energy_control"
		report.record_step(intent.to_dictionary().merged({"test_variant": label}), result)
		var state: Dictionary = result["state"]
		assert_eq(state["allies"][waiting["allies"].find(GUARD)], RESERVE)
		assert_eq(state["reserve"], "")
		assert_true(session.current_opportunity().replacement_choices.is_empty())
		assert_eq(state["step"], waiting["step"] + 1)
		assert_eq(state["round"], waiting["round"] + 1)
		var opportunity := session.current_opportunity()
		assert_eq(opportunity.kind, "action", "Resume to a stable action opportunity")
		assert_eq(opportunity.actors, [RESERVE], "The resumed ally turn offers the seated reserve")
		assert_eq(Fixture.power_count(state["units"][RESERVE], "last_standing"), 0)
		_assert_reserve_request_order(result, waiting, grant_energy)
	assert_eq(_catalog.power(ENTRY_RULE + "_power"), null, "The authored catalog is isolated from the probe")
	assert_eq(_catalog.power("last_standing").reactions[1].operations.size(), 2)
	var path := OS.get_environment(BattleTraceExport.OUTPUT_ENV)
	if not path.is_empty() and _check(report.write(path) == OK, "Export both replacement outcomes"):
		var exported: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		assert_eq(exported["steps"].size(), 2)
		for step: Dictionary in exported["steps"]:
			var trace: Array = step["result"]["trace"]
			var enqueued: Dictionary = trace.filter(func(row): return row["kind"] == "action_request_enqueued")[0]
			var checked: Dictionary = trace.filter(func(row): return row["kind"] == "request_checked")[0]
			assert_eq(enqueued["details"]["request_id"], checked["details"]["request_id"])
			assert_eq(enqueued["event_id"], checked["details"]["request"]["request_operation_source"]["event_id"])


func test_reserve_entry_request_overflow_preserves_insertion() -> void:
	var session := _reserve_waiting(_reserve_request_catalog(true, 129))
	if session == null:
		return
	var before := session.checkpoint()
	var intent := BattleIntent.replacement(session.current_opportunity(), GUARD)
	var rejected := session.submit(intent).to_dictionary()
	if not _check(rejected.has("error"), "Reject replacement whose entry generates more than 128 requests"):
		return
	assert_eq(_trace(rejected, "reserve_entered", "", 0).size(), 1, "Seating took place inside the discarded candidate")
	var checked := _trace(rejected, "request_checked", "", 0).size()
	assert_true(checked > 0 and checked < Ctx_ResolutionLimits.MAX_WORK,
		"Reactions and dequeued requests consume the same candidate's work budget")
	assert_eq(_trace(rejected, "resolution_limit", "", 0).size(), 1)
	assert_true(_trace(rejected, "candidate_ready", "", 0).is_empty())
	assert_eq(session.checkpoint(), before, "Retain the original seats, reserve, replacement and progression point")
	assert_eq(BattleIntent.replacement(session.current_opportunity(), GUARD).to_dictionary(), intent.to_dictionary())


func test_last_reserve_choice_can_accept_defeat() -> void:
	var session := _reserve_waiting(_catalog)
	if session == null:
		return
	var window := session.current_opportunity()
	assert_eq(window.kind, "last_chance")
	assert_eq(window.replacement_choices.size(), 4)
	var result := session.submit(BattleIntent.accept_defeat(window))
	assert_eq(result.window.kind, "terminal")
	assert_eq(result.state["winner"], "enemy")
	assert_eq(result.state["reserve"], RESERVE)
	assert_true(result.window.replacement_choices.is_empty())


func test_event_contract_rejects_unavailable_identity() -> void:
	var rule := BattleEventReaction.new()
	rule.id = "event_scope_probe"
	rule.display_name = "Event scope probe"
	rule.event = "unit_entered"
	rule.scope = "target"
	rule.conditions = []
	rule.operations = [Fixture.operation("change_energy", "power.holder", {"amount": 1})]
	assert_eq(Validate_PowerResponse.validation_error(rule), "")
	for scope: String in ["turn", "action", "damage"]:
		rule.once_per = scope
		var error := Validate_PowerResponse.validation_error(rule)
		assert_true("unit_entered" in error and scope in error, "Name the event and unavailable identity: %s" % error)
	rule.event = "health_lost"
	for scope: String in ["action", "damage"]:
		rule.once_per = scope
		assert_eq(Validate_PowerResponse.validation_error(rule), "", "Damage callbacks can use %s scope" % scope)
	rule.event = "damage_finished"
	assert_false(Validate_PowerResponse.validation_error(rule).is_empty(), "Whole damage has no single target for response scope")
	rule.scope = "source"
	assert_eq(Validate_PowerResponse.validation_error(rule), "", "Whole damage has a source and a damage identity")
	rule.conditions = [{"left": "event.recipient", "compare": "eq", "right": GUARD}]
	assert_false(Validate_PowerResponse.validation_error(rule).is_empty(), "A share recipient is not exposed on whole damage")
	rule.conditions = []
	rule.scope = "field"
	rule.once_per = "turn"
	rule.event = "round_started"
	assert_true("turn" in Validate_PowerResponse.validation_error(rule), "Round preparation does not have a personal Turn identity")
	rule.event = "round_ended"
	assert_true("turn" in Validate_PowerResponse.validation_error(rule), "Round Finish uses the faction identity")
	rule.event = "turn_ended"
	assert_eq(Validate_PowerResponse.validation_error(rule), "", "Personal Finish has a Turn identity")


func _reserve_request_catalog(grant_energy: bool, request_count: int = 1) -> BattleCatalog:
	var catalog := _catalog.duplicate() as BattleCatalog
	catalog.units = _catalog.units.duplicate()

	catalog.powers = _catalog.powers.duplicate()
	catalog.skills = _catalog.skills.duplicate()
	var original := _catalog.unit("reserve")
	var reserve := original.duplicate() as BattleUnitDefinition
	reserve.starting_powers = original.starting_powers.duplicate()
	catalog.units[catalog.units.find(original)] = reserve
	var original_power := _catalog.power("last_standing")
	var original_reaction := original_power.reactions[1]
	var power := original_power.duplicate() as BattlePowerDefinition
	var response := original_reaction.duplicate() as BattleEventReaction
	response.operations = original_reaction.operations.filter(func(spec): return spec.op != "ensure_charge")
	if grant_energy:
		response.operations.push_front(Fixture.operation("change_energy", "event.entered_unit", {"amount": 1}))
	power.reactions = [original_power.reactions[0], response]
	catalog.powers[catalog.powers.find(original_power)] = power
	var skill := BattleSkill.new()
	skill.id = ENTRY_SKILL
	skill.display_name = "Reserve energy probe"
	skill.target_rule = BattleSkill.Target.SELF
	skill.energy_cost = 2
	skill.effects = [Fixture.operation("change_energy", "action.actor", {"amount": 1})]
	var requests: Array[BattleOperationSpec] = []
	requests.resize(request_count)
	requests.fill(Fixture.operation("request_action", "event.entered_unit", {}, skill))
	var entry_rule := BattleEventReaction.new()
	entry_rule.id = ENTRY_RULE
	entry_rule.display_name = "Reserve entry request probe"
	entry_rule.event = "unit_entered"
	entry_rule.scope = "target"
	entry_rule.priority = -1
	entry_rule.conditions = []
	entry_rule.operations = requests
	Fixture.give_reaction(catalog, reserve, entry_rule)
	return catalog


func _reserve_waiting(content: BattleCatalog) -> BattleSession:
	var catalog := content.duplicate() as BattleCatalog
	catalog.units = content.units.duplicate()
	catalog.skills = content.skills.duplicate()
	catalog.encounter = content.encounter.duplicate() as BattleEncounter
	catalog.encounter.setup = content.encounter.setup.duplicate() as BattleEncounterSetup
	var sweep := Fixture.damage_skill("sweep_all_fallen_seats", 1, 108, 18)
	sweep.effects[0].distribution = BattleOperationSpec.Distribution.GROUP
	var original_boss := content.unit("boss")
	var boss := original_boss.duplicate() as BattleUnitDefinition
	sweep.skill_type = "skill_2"

	Fixture.equip(catalog, boss, sweep)
	catalog.units[catalog.units.find(original_boss)] = boss
	var modifiers := {}
	if content.skill(ENTRY_SKILL) != null:
		modifiers = {"units": {"reserve": {"opening_energy_delta": 1 - catalog.unit("reserve").max_energy}}}
	var prepared := BattleBuildInitialState.build(_starting_party, "reserve-test", catalog, modifiers)
	if not _check(prepared["error"].is_empty(), "Validate replacement scenario content: %s" % prepared["error"]):
		return null
	var initial: Dictionary = prepared["state"]
	if not _check(not initial.is_empty(), "Build reserve-entry fixture"):
		return null
	for id in initial["allies"]:
		initial["units"][id]["hp"] = 1
	for id in ["e:left", "e:right"]:
		initial["units"][id]["hp"] = 0
	var session := BattleSession.new(initial, catalog)
	if not _check(session.begin().to_dictionary().has("state"), "Open reserve-entry fixture"):
		return null
	if not _check(_spend_player_uses(session, catalog).has("state"), "Reach the scripted enemy turn"):
		return null
	var attack := session.next_enemy_intent()
	if not _check(attack != null and _complete_skill(session, _submit(session, attack)).has("state"), "One sweep defeats all four active allies"):
		return null
	var waiting := session.checkpoint()
	_check(Fixture.power_count(waiting["units"][RESERVE], "last_standing") == 4 and waiting["units"][RESERVE]["charge"] == 0,
		"Four actual defeats stack the reserve set before its owner enters")
	return session if _check(session.current_opportunity().replacement_choices.size() == 4, "Offer all four fallen seats before declaring defeat") else null


func _assert_reserve_request_order(result: Dictionary, waiting: Dictionary, grant_energy: bool) -> void:
	var entered := _trace(result, "reserve_entered", "", 0)
	var event := _trace(result, "event", "unit_entered", 0)
	var enqueued := _trace(result, "action_request_enqueued", "unit_entered", 0)
	var equipment := _trace(result, "operation", "unit_entered", 0, "refill_on_entry")
	var taken := _trace(result, "action_request_taken", "", 0)
	var checked := _trace(result, "request_checked", "", 0)
	var window := _trace(result, "window_opened", "", 0)
	var resumed := _trace(result, "turn_ended", "", 0)
	var ready := _trace(result, "candidate_ready", "", 0)
	if not _check([entered.size(), event.size(), enqueued.size(), equipment.size(), taken.size(), checked.size(),
			resumed.size(), window.size(), ready.size()]
			== [1, 1, 1, 2 if grant_energy else 1, 1, 1, 1, 1, 1], "Observe each replacement boundary exactly once"):
		return
	var handoff := [entered[0], event[0], enqueued[0]] + equipment + [taken[0], checked[0], resumed[0], window[0], ready[0]]
	var sequences: Array = handoff.map(func(row): return row["sequence"])
	var sorted := sequences.duplicate()
	sorted.sort()
	assert_eq(sequences, sorted, "Seat, dispatch, enqueue, finish ECA, take, check and publish in order")
	var request_id: String = enqueued[0]["details"]["request_id"]
	assert_false(request_id.is_empty())
	assert_eq(event[0]["details"]["entered_unit"], RESERVE)
	assert_eq(event[0]["action_id"], "")
	var waiting_turn := BattleTurnState.turn_id(waiting)
	var replacement_id: String = entered[0]["details"]["replacement_id"]
	assert_true(replacement_id.begins_with(result["attempt_id"] + "/replacement/"))
	assert_eq(entered[0]["replacement_id"], replacement_id)
	assert_eq(event[0]["replacement_id"], replacement_id)
	assert_eq(event[0]["resume_turn_id"], waiting_turn)
	assert_eq(event[0]["turn_id"], "")
	assert_eq(resumed[0]["turn_id"], waiting_turn, "Close the interrupted turn once before opening the next")
	assert_eq(event[0]["event_id"], enqueued[0]["event_id"])
	assert_eq(equipment[-1]["details"]["operation"], "change_count")
	assert_eq(taken[0]["details"]["request_id"], request_id)
	assert_eq(checked[0]["details"]["request_id"], request_id)
	assert_eq(checked[0]["details"]["request"]["request_operation_source"]["event_id"], event[0]["event_id"])
	assert_eq(checked[0]["details"]["request"]["parent_action_id"], "")
	assert_eq(checked[0]["turn_id"], "")
	assert_eq(checked[0]["replacement_id"], replacement_id)
	assert_eq(checked[0]["details"]["accepted"], grant_energy)
	assert_eq(checked[0]["details"]["reason"], "" if grant_energy else "not_enough_resources")
	var start := _trace(result, "action_started", "", 0)
	var finish := _trace(result, "action_finished", "", 0)
	if grant_energy and _check(start.size() == 1 and finish.size() == 1, "The charged action runs and finishes once"):
		assert_eq(equipment[0]["details"]["operation"], "change_energy")
		assert_eq(start[0]["details"]["before"]["energy"], 2)
		assert_eq(start[0]["details"]["after"]["energy"], 0)
		assert_eq(start[0]["turn_id"], event[0]["turn_id"])
		assert_eq(start[0]["parent_action_id"], "")
		assert_false(start[0]["action_id"].is_empty())
		assert_eq(start[0]["action_id"], checked[0]["action_id"])
		assert_eq(start[0]["action_id"], finish[0]["action_id"])
		assert_eq(start[0]["request_id"], request_id)
		assert_true(checked[0]["sequence"] < start[0]["sequence"] and start[0]["sequence"] < finish[0]["sequence"]
			and finish[0]["sequence"] < resumed[0]["sequence"], "Finish the action before resuming progression")
	elif not grant_energy:
		assert_true(start.is_empty() and finish.is_empty(), "The refused request starts and pays for no action")
	_assert_reserve_observer_window(result, event[0]["event_id"], request_id, grant_energy)


func _assert_reserve_observer_window(result: Dictionary, event_id: String, request_id: String, grant_energy: bool) -> void:
	var observer := ObserverProbe.open(result)
	var entered := ObserverProbe.find(observer, func(r): return r.kind == "event" and r.event_id == event_id)
	var queued := ObserverProbe.find(observer, func(r): return r.kind == "action_request_enqueued" and r.details.request_id == request_id)
	var energy := ObserverProbe.find(observer, func(r): return r.kind == "operation" and r.event_id == event_id and r.details.operation == "change_energy")
	assert_false(entered.is_empty(), "Find the recorded unit entry")
	if _check(not queued.is_empty(), "The entry response queues the derived request"):
		assert_eq(queued.raw.event_id, event_id)
		assert_eq(not energy.is_empty(), grant_energy)
		if grant_energy and not energy.is_empty():
			assert_true(queued.row.sequence < energy.row.sequence, "The request precedes the energy write")
			var text := ObserverProbe.reveal(observer, energy)
			assert_true("change_energy" in text and event_id in text)
	var taken := ObserverProbe.find(observer, func(r): return r.kind == "action_request_taken" and r.details.request_id == request_id)
	var checked := ObserverProbe.find(observer, func(r): return r.kind == "request_checked" and r.details.request_id == request_id)
	if _check(not taken.is_empty() and not checked.is_empty(), "Find delivery and recheck by the same request"):
		assert_true(taken.row.sequence < checked.row.sequence)
		var text := ObserverProbe.reveal(observer, checked)
		assert_true(event_id in text and request_id in text)
		assert_eq(checked.raw.details.accepted, grant_energy)
		if not grant_energy:
			assert_true("not_enough_resources" in text)
	observer.free()


func test_derived_actions() -> void:
	var catalog := _catalog
	var variant := catalog.duplicate() as BattleCatalog
	variant.units = catalog.units.duplicate()

	variant.powers = catalog.powers.duplicate()
	var striker := catalog.unit("striker").duplicate() as BattleUnitDefinition
	var unit_index := variant.units.find(catalog.unit("striker"))
	var rule := BattleEventReaction.new()
	rule.id = "extra_shot_test"
	rule.display_name = "派生行动测试"
	rule.event = "action_finished"
	rule.scope = "source"
	rule.conditions = [
		{"left": "event.action_kind", "compare": "eq", "right": "shot"},
	]
	rule.operations = [
		Fixture.operation("request_action", "event.selected_target", {}, variant.skill("single")),
		Fixture.operation("request_action", "power.holder", {}, variant.skill("single")),
		Fixture.operation("request_action", "event.selected_target", {}, variant.skill("breaker_single")),
	]
	striker.starting_powers = striker.starting_powers.duplicate()
	variant.units[unit_index] = striker
	Fixture.give_reaction(variant, striker, rule)
	var session := _open(variant)
	if session == null:
		return
	var result := session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, "single", "e:boss")).to_dictionary()
	if not _check(result.has("state"), "Resolve action with derived requests"):
		return
	var shots: Array = result["facts"].filter(func(fact): return fact["kind"] == "action_started")
	_check(shots.map(func(fact): return fact["skill"]) == ["single", "single", "breaker_single"],
		"Drain accepted derived actions in request order")
	assert_eq(BattleTurnState.for_actor(result["state"], STRIKER)["status"], BattleTurnState.FINISH,
		"Only the primary skill moves its caster toward personal Finish")
	var requests := _trace(result, "request_checked", "", 0)
	_check(requests.size() == 3 and requests[1]["details"]["reason"] == "target_ineligible",
		"Revalidate each derived request against its current target")
	var events := _trace(result, "reaction_conditions", "action_finished", 0, rule.id)
	_check(events.size() == 3 and not events[1]["details"]["passed"] and not events[2]["details"]["passed"],
		"Distinguish eligible false conditions from rules excluded during filtering")
	_check(catalog.power(rule.id + "_power") == null and catalog.unit("striker").starting_powers.is_empty(), "Isolate authored test variant")


func test_opening_modifiers() -> void:
	var modifiers := {"units": {"striker": {"opening_energy_delta": -8, "opening_charge_delta": 40}}}
	var initial: Dictionary = BattleBuildInitialState.build(_starting_party, "modifier-test", _catalog, modifiers)["state"]
	if not _check(not initial.is_empty() and initial["round"] == 0 and initial["phase"] == "preparation", "Keep construction separate from round preparation"):
		return
	var session := BattleSession.new(initial, _catalog)
	modifiers["units"]["striker"]["opening_energy_delta"] = -40
	var opened := session.begin().to_dictionary()
	if not _check(opened.has("state"), "Begin with captured outer-game modifiers"):
		return
	var unit: Dictionary = opened["state"]["units"][STRIKER]
	_check(unit["energy"] == 32 and unit["charge"] == 40, "Apply only the detached opening modifiers")
	_check(opened["state"]["step"] == 1 and session.begin().to_dictionary().has("error"), "Begin exactly once")


func _open(catalog: BattleCatalog) -> BattleSession:
	var prepared := BattleBuildInitialState.build(_starting_party, "test-battle", catalog)
	var error: String = prepared["error"]
	if not _check(error.is_empty(), "Validate catalog and production rules: %s" % error):
		return null
	var session := BattleSession.new(prepared["state"], catalog)
	var began := session.begin().to_dictionary()
	if _trace_export != null:
		_trace_export.record_step({"type": "begin", "table_id": session.table_id(), "step": 0}, began)
	return session if _check(began.has("state"), "Open first player round") else null


func _submit(session: BattleSession, intent: BattleIntent) -> Dictionary:
	var result := session.submit(intent).to_dictionary()
	if _trace_export != null and intent != null:
		_trace_export.record_step(intent.to_dictionary(), result)
	return result


func _complete_skill(session: BattleSession, result: Dictionary) -> Dictionary:
	if not result.has("window") or result["window"]["kind"] != "playback":
		return result
	var id: String = result["window"]["playback_id"]
	var resumed := session.complete_playback(id).to_dictionary()
	if _trace_export != null:
		_trace_export.record_step({"type": "complete_playback", "playback_id": id}, resumed)
	return resumed


func _spend_player_uses(session: BattleSession, catalog: BattleCatalog) -> Dictionary:
	var result := {}
	var units: Dictionary = session.checkpoint()["units"]
	for actor: String in session.current_opportunity().actors:
		var skill_id := catalog.unit(units[actor]["definition"]).skill_id("skill_1")
		result = _complete_skill(session, _submit(session, BattleIntent.action(session.current_opportunity(), actor, skill_id, "e:boss")))
		if result.has("error"):
			return result
	return result


func _trace(outcome: Dictionary, kind: String, event: String, hit_index: int, reaction_id: String = "") -> Array:
	return outcome["trace"].filter(func(entry):
		return entry["kind"] == kind and entry["event"] == event and entry["hit_index"] == hit_index \
			and (reaction_id.is_empty() or entry["operation_source"].get("reaction_id", entry["details"].get("reaction_id")) == reaction_id))


func _check(passed: bool, description: String) -> bool:
	assert_true(passed, description)
	return passed
