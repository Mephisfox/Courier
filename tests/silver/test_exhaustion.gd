extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 2] Verify live energy, shared depletion rules and reusable lifetime clocks
## @GenChain: [Room entry, accepted payment and damage requests] -> (apply resources and advance faction prepares) -> [Observed energy, charge and Power lifetime]
## @GenUnit: Return: Flat GUT assertions for configuration, eligibility and live resource timing
## @Invariant: Authority: Energy and exhaustion regression checks | LegalPath: Use normal room content and battle stages | Never: Mutate authored resources
## @TestTier: silver
## @TestBasis: BattleRoom 解析器重写方案.md

const ENCOUNTER := "res://10_Content/Battle/Encounters/regular.tres"
const DEFAULTS := preload("res://10_Content/NewGame/defaults.tres")
const Fixture := preload("res://tests/support/battle_test_content.gd")
const STRIKER := "a:striker"
const BOSS := "e:boss"


func test_opening_zero_is_a_snapshot_with_independent_charge() -> void:
	var entry := _prepare()
	if entry == null:
		return
	var definition := entry.catalog.unit("striker")
	definition.max_energy = 240
	definition.energy_unit = 40
	var modifiers := {"units": {"striker": {"opening_energy_delta": -240, "opening_charge_delta": 7}}}
	var initial := _initial(entry, modifiers)
	if initial.is_empty():
		return
	var run := Fixture.candidate(initial, entry.catalog)
	BattleResolution.opening(run)
	var unit: Dictionary = run.table["units"][STRIKER]
	assert_eq(unit["max_energy"], 240)
	assert_eq(unit["energy_unit"], 40)
	assert_eq(unit["energy"], 0)
	assert_eq(unit["charge"], 7)
	assert_true(_exhaustion(unit).is_empty())
	var write := Fixture.change_energy(run, STRIKER, STRIKER, 40)
	assert_eq(write["actual"], 40)
	assert_eq(unit["charge"], 47)


func test_accepted_skill_payment_exhausts_before_its_heal_and_recovery() -> void:
	var entry := _prepare()
	if entry == null:
		return
	var definition := entry.catalog.unit("striker")
	definition.max_energy = 95
	definition.energy_unit = 40
	var skill := BattleSkill.new()
	skill.id = "exhausting_heal"
	skill.display_name = "耗尽精力的治疗"
	skill.target_rule = BattleSkill.Target.SELF
	skill.energy_cost = 80
	definition.base_attack = 100
	skill.effects = [Fixture.operation("change_energy", "action.selected_target", {"amount": 25}),
		Fixture.operation("restore_health", "action.selected_target", {"power_percent": 11})]
	Fixture.equip(entry.catalog, definition, skill)
	var initial := _initial(entry, {"units": {"striker": {"opening_energy_delta": -15}}})
	if initial.is_empty():
		return
	var base_hp := definition.hp - 20
	initial["units"][STRIKER]["hp"] = base_hp
	var session := BattleSession.new(initial, entry.catalog)
	var started := session.begin()
	assert_eq(started.error, "")
	if not started.error.is_empty():
		return
	var settled := session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, skill.id, STRIKER))
	assert_eq(settled.error, "")
	if not settled.error.is_empty():
		return
	var unit: Dictionary = settled.state["units"][STRIKER]
	assert_eq(unit["hp"], base_hp + 11, "The healing portion is still applied")
	assert_eq(unit["energy"], 0)
	assert_eq(unit["charge"], 80, "Only the real 80-point payment changes charge")
	assert_eq(_exhaustion(unit).get("remaining_duration"), 2)
	var resumed := session.complete_playback(session.current_opportunity().playback_id)
	assert_eq(resumed.error, "")
	if not resumed.error.is_empty():
		return
	unit = resumed.state["units"][STRIKER]
	assert_eq(unit["energy"], 0, "Personal Finish's recovery is also blocked")
	assert_eq(_exhaustion(unit).get("remaining_duration"), 2, "Personal Finish does not tick exhaustion")


func test_depleting_damage_recovers_only_on_second_holder_faction_prepare() -> void:
	var entry := _prepare()
	if entry == null:
		return
	var initial := _initial(entry)
	if initial.is_empty():
		return
	var run := Fixture.candidate(initial, entry.catalog)
	Progress_Round.begin_round(run)
	var unit: Dictionary = run.table["units"][STRIKER]
	unit["energy"] = 5
	unit["charge"] = 30
	var request := DD_Request.new(BOSS, STRIKER, 0, 12)
	assert_false(Fixture.damage(run, request).is_empty())
	var power := _exhaustion(unit)
	assert_eq(power.get("remaining_duration"), 2)
	assert_eq(unit["charge"], 35, "Charge follows the five points actually lost")
	var blocked := Fixture.change_energy(run, STRIKER, STRIKER, 12)
	assert_eq(blocked["actual"], 0)
	assert_eq(blocked["reason"], Hook_EnergyRecovery.RECOVERY_BLOCKED)
	assert_eq(blocked["recovery_blocks"][0]["power_instance_id"], power["instance_id"])
	assert_eq(unit["charge"], 35)
	Progress_Round.begin_round(run)
	assert_eq(_exhaustion(unit).get("remaining_duration"), 2, "The enemy's Prepare does not count")
	Progress_Round.begin_round(run)
	assert_eq(_exhaustion(unit).get("remaining_duration"), 1)
	assert_false(Fixture.damage(run, request).is_empty())
	assert_eq(_exhaustion(unit).get("instance_id"), power.get("instance_id"), "Damage on zero cannot refresh exhaustion")
	assert_eq(_exhaustion(unit).get("remaining_duration"), 1)
	Progress_Round.begin_round(run)
	assert_eq(unit["energy"], 0)
	assert_eq(unit["charge"], 35)
	Progress_Round.begin_round(run)
	assert_eq(run.failure, "")
	assert_true(_exhaustion(unit).is_empty(), "Expiry removes the Power before the refill")
	assert_eq(unit["energy"], 40)
	assert_eq(unit["charge"], 75)
	var expiries := run.input_record.facts.filter(func(fact): return fact.kind == "power_expired")
	var refills := run.input_record.facts.filter(func(fact): return fact.kind == "energy_changed" and fact.actual_energy > 0)
	assert_eq(expiries.size(), 1)
	assert_eq(refills.size(), 1)
	if expiries.size() == 1 and refills.size() == 1:
		assert_eq(expiries[0].power_instance_id, power.instance_id)
		assert_eq(refills[0].actual_energy, 40)
		assert_eq(refills[0].operation_source.power_instance_id, power.instance_id)


func test_another_round_clock_can_refill_its_source_and_trigger_a_follow_up() -> void:
	var entry := _prepare()
	if entry == null:
		return
	var timed := BattlePowerDefinition.new()
	timed.id = "lend_recovery"
	timed.display_name = timed.id
	timed.duration_clock = "round_prepare"
	timed.duration = 1
	timed.reactions = [Fixture.reaction("refill_lender", "power_expired", "expired_instance",
		[{"left": "power.remaining_duration", "compare": "eq", "right": 0}],
		[Fixture.operation("refill_energy", "power.source", {})])]
	entry.catalog.add_power(timed)
	var reward := BattleSkill.new()
	reward.id = "recovery_reward"
	reward.display_name = reward.id
	reward.target_rule = BattleSkill.Target.SELF
	reward.effects = [Fixture.operation("ensure_charge", "action.actor", {"amount": BattleResourceScale.MAX_CHARGE})]
	var observer := BattlePowerDefinition.new()
	observer.id = "reward_recovery"
	observer.display_name = observer.id
	observer.reactions = [Fixture.reaction("reward", "energy_changed", "target",
		[{"left": "event.actual_energy", "compare": "gt", "right": 0}],
		[Fixture.operation("request_action", "power.holder", {}, reward)])]
	entry.catalog.add_power(observer)
	assert_eq(entry.catalog.validation_error(), "")
	var run := Fixture.candidate(entry.initial, entry.catalog)
	run.table.units[BOSS].energy = 1
	var ally := Fixture.mount(run, STRIKER, BOSS, timed)["after"] as Dictionary
	var enemy := Fixture.mount(run, BOSS, STRIKER, timed)["after"] as Dictionary
	Fixture.mount(run, BOSS, BOSS, observer)
	Progress_Round.begin_round(run)
	assert_eq(run.failure, "")
	var expiries := run.input_record.facts.filter(func(fact): return fact.kind == "power_expired")
	assert_eq(expiries.map(func(fact): return fact.power_instance_id), [ally.instance_id])
	if expiries.size() == 1:
		assert_eq(expiries[0].before.remaining_duration, 1)
		assert_true(expiries[0].after.is_empty())
	assert_eq(run.table.units[BOSS].powers[enemy.power_key].remaining_duration, 1)
	var energy := run.input_record.facts.filter(func(fact): return fact.kind == "energy_changed")
	assert_eq(energy.map(func(fact): return fact.recipient), [BOSS])
	if energy.size() == 1:
		assert_eq(energy[0].source, STRIKER)
		assert_eq(energy[0].operation_source.power_instance_id, ally.instance_id)
	var actions := run.input_record.facts.filter(func(fact): return fact.kind == "action_started" and fact.skill == reward.id)
	assert_eq(actions.size(), 1)
	if actions.size() == 1:
		assert_eq(actions[0].parent_cause_id, actions[0].action_id)
		var checks := run.input_record.trace.filter(func(row): return row.kind == "request_checked" and row.action_id == actions[0].action_id)
		assert_eq(checks.size(), 1)
		if checks.size() == 1:
			assert_eq(checks[0].cause_id, actions[0].action_id)
			assert_eq(checks[0].parent_cause_id, actions[0].request_id)
	assert_eq(run.table.units[BOSS].charge, BattleResourceScale.MAX_CHARGE)
	assert_eq(run.requests.pending_actions(), 0)


func test_expiry_response_failure_aborts_prepare_before_its_next_boundary() -> void:
	var entry := _prepare()
	if entry == null:
		return
	var timed := entry.catalog.exhaustion.duplicate(true) as BattlePowerDefinition
	timed.id = "one_prepare_exhaustion"
	timed.duration = 1
	entry.catalog.add_power(timed)
	var loop := BattlePowerDefinition.new()
	loop.id = "reverse_each_write"
	loop.display_name = loop.id
	loop.reactions = [
		Fixture.reaction("lose", "energy_changed", "target", [{"left": "event.actual_energy", "compare": "gt", "right": 0}],
			[Fixture.operation("change_energy", "power.holder", {"amount": -1})]),
		Fixture.reaction("gain", "energy_changed", "target", [{"left": "event.actual_energy", "compare": "lt", "right": 0}],
			[Fixture.operation("change_energy", "power.holder", {"amount": 1})])]
	entry.catalog.add_power(loop)
	assert_eq(entry.catalog.validation_error(), "")
	var run := Fixture.candidate(entry.initial, entry.catalog)
	run.table.units[STRIKER].energy = 0
	var instance := Fixture.mount(run, STRIKER, STRIKER, timed)["after"] as Dictionary
	Fixture.mount(run, STRIKER, STRIKER, loop)
	Progress_Round.begin_round(run)
	assert_false(run.failure.is_empty())
	assert_false(run.input_record.facts.any(func(fact): return fact.kind in ["cycle_started", "round_started"]))
	var limits := run.input_record.trace.filter(func(row): return row.kind == "resolution_limit")
	assert_eq(limits.size(), 1)
	if limits.size() == 1:
		assert_true(limits[0].details.cause_chain.any(func(cause): return cause.get("power_instance_id") == instance.instance_id))


func test_inactive_clocks_and_action_only_mounts_reject_unreachable_expiry() -> void:
	var entry := _prepare()
	if entry == null:
		return
	var definition := BattlePowerDefinition.new()
	definition.id = "validate_clock"
	definition.display_name = definition.id
	entry.catalog.add_power(definition)
	definition.duration = 1
	assert_false(entry.catalog.validation_error().is_empty(), "An unclocked Power cannot spend a duration")
	definition.duration = 0
	definition.uses = 1
	assert_false(entry.catalog.validation_error().is_empty(), "No use clock consumes the configured use")
	definition.uses = 0
	definition.reactions = [Fixture.reaction("recover", "power_expired", "expired_instance", [],
		[Fixture.operation("refill_energy", "power.holder", {})])]
	assert_true("到期响应" in entry.catalog.validation_error())
	definition.ownership = "action"
	assert_true("到期响应" in entry.catalog.validation_error())
	definition.ownership = "unit"
	definition.duration_clock = "turn_finish"
	definition.duration = 1
	assert_eq(entry.catalog.validation_error(), "")
	var temporary := Fixture.operation("apply_power", "action.actor", {}, definition)
	temporary.application = BattleOperationSpec.Application.BEFORE_UNTIL_ACTION_END
	var skill := BattleSkill.new()
	skill.id = "temporary_clock"
	skill.display_name = skill.id
	skill.effects = [temporary]
	entry.catalog.add_skill(skill)
	assert_true(skill.id in entry.catalog.validation_error(), "An action-scoped application has no unit clock")
	temporary.application = BattleOperationSpec.Application.BEFORE_EFFECTS
	assert_eq(entry.catalog.validation_error(), "")


func test_damage_uses_the_recipient_energy_capacity_for_mitigation() -> void:
	var entry := _prepare()
	if entry == null:
		return
	var definition := entry.catalog.unit("striker")
	definition.max_energy = 95
	definition.energy_unit = 40
	var initial := _initial(entry)
	if initial.is_empty():
		return
	var run := Fixture.candidate(initial, entry.catalog)
	BattleRoundState.begin_round(run.table)
	var unit: Dictionary = run.table["units"][STRIKER]
	unit["energy"] = 49
	unit["base_defense"] = 0
	run.table["units"][BOSS]["base_attack"] = 90
	var request := DD_Request.new(BOSS, STRIKER, 100, 1)
	var hp: int = unit["hp"]
	assert_false(Fixture.damage(run, request).is_empty())
	assert_eq(unit["energy"], 48)
	assert_eq(unit["hp"], hp - 30, "48/95 is above half")
	assert_false(Fixture.damage(run, request).is_empty())
	assert_eq(unit["energy"], 47)
	assert_eq(unit["hp"], hp - 30 - 60, "47/95 is below half and remains positive")


func _prepare() -> BattleEntry:
	var paths := DEFAULTS.party.map(func(character: CharacterDefinition): return character.resource_path)
	var result := BattlePrepareRoom.prepare("exhaustion_contract", ENCOUNTER, {"party": paths})
	assert_eq(result["error"], "")
	return result["entry"]


func _initial(entry: BattleEntry, modifiers: Dictionary = {}) -> Dictionary:
	var result := BattleBuildInitialState.build(entry.party, "exhaustion_contract", entry.catalog, modifiers)
	assert_eq(result["error"], "")
	return result["state"]


func _exhaustion(unit: Dictionary) -> Dictionary:
	return unit["powers"].get("exhaustion", {})
