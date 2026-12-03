extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 1] Exercise ordered resource operations and a recipient's post-debit damage tier
## @GenChain: [Prepared encounter, skill and equipped Power] -> (submit one action through Session) -> [Actual debit, life loss and synchronous recovery]
## @GenUnit: Return: Order-sensitive outcomes and a repeatable author prediction
## @Invariant: Authority: Expected results from authored rules | LegalPath: Run production admissions and settlement | Never: Mock a write or infer its timing from final HP
## @TestTier: silver
## @TestBasis: BattleRoom 领域函数内核治理方案.md

const Fixture := preload("res://tests/support/battle_test_content.gd")
const DEFAULTS := preload("res://10_Content/NewGame/defaults.tres")
const CHARM := preload("res://10_Content/Battle/Powers/return_breath.tres")
const NULLIFY_ENERGY := preload("res://tests/fixtures/shared_ops/nullify_energy.tres")
const ENCOUNTER := "res://10_Content/Battle/Encounters/regular.tres"
const BREAKER := "a:breaker"
const BOSS := "e:boss"


func _entry() -> BattleEntry:
	var party := DEFAULTS.party.map(func(member: CharacterDefinition): return member.resource_path)
	var prepared := BattlePrepareRoom.prepare("domain_order", ENCOUNTER, {"party": party})
	assert_eq(prepared.error, "")
	return prepared.entry


func _cast(entry: BattleEntry, actor: String, skill_id: String, target: String) -> BattleUpdate:
	var session := BattleSession.new(entry.initial, entry.catalog)
	var opened := session.begin()
	assert_eq(opened.error, "")
	if not opened.error.is_empty():
		return opened
	var update := session.submit(BattleIntent.action(session.current_opportunity(), actor, skill_id, target))
	assert_eq(update.error, "")
	return update


func test_mixed_gain_and_debit_are_ambiguous_in_either_configuration_order() -> void:
	for amounts in [[18, -20], [-20, 18]]:
		var entry := _entry()
		var skill := BattleSkill.new()
		skill.id = "mixed_energy"
		skill.display_name = skill.id
		for amount in amounts:
			skill.effects.append(Fixture.operation("change_energy", "action.actor", {"amount": amount}))
		entry.catalog.add_skill(skill)
		var error := entry.catalog.validation_error()
		assert_true(skill.id in error and "精力收支" in error, error)


func _breaker_hit(start_energy: int) -> Dictionary:
	var entry := _entry()
	if entry == null:
		return {}
	Fixture.give_power(entry.catalog, entry.catalog.unit("boss"), CHARM)
	assert_eq(entry.catalog.validation_error(), "")
	var target: Dictionary = entry.initial.units[BOSS]
	target.max_energy = 100
	target.energy = start_energy
	target.charge = 0
	var update := _cast(entry, BREAKER, "breaker_hit", BOSS)
	if not update.error.is_empty():
		return {}
	var formula := update.trace.filter(func(row): return row.kind == "damage_calculated")
	var losses := update.facts.filter(func(fact): return fact.kind == "health_lost")
	assert_eq(formula.size(), 1)
	assert_eq(losses.size(), 1)
	if formula.size() != 1 or losses.size() != 1:
		return {}
	var row: Dictionary = formula[0].details
	var loss: Dictionary = losses[0]
	assert_eq(row.damage_id, loss.damage_id)
	var claimed := update.trace.filter(func(record):
		return record.kind == "power_trigger_marked" and record.details.operation == "change_energy")
	assert_eq(claimed.size(), 1)
	if claimed.size() == 1:
		assert_eq(claimed[0].details.trigger_fact_sequence, loss.fact_sequence)
	var order: Array = []
	for fact in update.facts:
		if fact.get("recipient") != BOSS:
			continue
		match fact.kind:
			"energy_changed": order.append([fact.kind, fact.actual_energy])
			"health_lost": order.append([fact.kind, fact.actual_damage])
	var unit: Dictionary = update.state.units[BOSS]
	return {"formula": [row.remaining_energy, row.multiplier_numerator, row.base_damage],
		"facts": order, "end": [unit.hp, unit.energy, unit.charge]}


func test_breaker_hit_uses_the_debit_before_return_charm_can_recover() -> void:
	# Both runs begin above half energy. Only the 60-point start crosses the tier boundary.
	var above := _breaker_hit(75)
	var below := _breaker_hit(60)
	assert_eq(above, {"formula": [51, 1, 86],
		"facts": [["energy_changed", -24], ["health_lost", 28], ["energy_changed", 4]], "end": [292, 55, 28]})
	assert_eq(below, {"formula": [36, 2, 86],
		"facts": [["energy_changed", -24], ["health_lost", 57], ["energy_changed", 4]], "end": [263, 40, 28]})
	assert_eq(_breaker_hit(24), {"formula": [0, 3, 86],
		"facts": [["energy_changed", -24], ["health_lost", 86], ["energy_changed", 4]], "end": [234, 4, 28]})


func test_recursive_damage_failure_unwinds_without_completing_the_hit() -> void:
	var entry := _entry()
	if entry == null:
		return
	var power := BattlePowerDefinition.new()
	power.id = "repeat_loss"
	power.display_name = "repeat loss"
	power.operations = [Fixture.on_event("repeat", "health_lost", "target", [],
		Fixture.operation("deal_damage", "power.holder", {"power_percent": 100}))]
	entry.catalog.add_power(power)
	assert_eq(entry.catalog.validation_error(), "")
	var run := Fixture.candidate(entry.initial, entry.catalog)
	Fixture.mount(run, BOSS, BOSS, power)
	# Each response deals a small positive hit so defeat cannot end the chain early.
	var boss: Dictionary = run.table.units[BOSS]
	boss.merge({"hp": 10000, "max_hp": 10000, "base_attack": 3, "base_defense": 0}, true)
	var result := Fixture.damage(run, DD_Request.for_turn(BREAKER, BOSS, 100))
	var facts := run.input_record.facts
	assert_true(facts.filter(func(fact): return fact.kind == "health_lost").size() > 1)
	assert_false(run.failure.is_empty())
	assert_eq(result, "")
	assert_true(facts.filter(func(fact): return fact.kind == "damage_finished").is_empty())
	assert_eq(run.current_event_id(), "")
	assert_eq(run.current_damage_id(), "")


func test_opening_mounts_veto_signed_energy_and_keep_authored_charge_independent() -> void:
	var party := DEFAULTS.party.map(func(member: CharacterDefinition): return member.resource_path)
	var breaker: CharacterDefinition = DEFAULTS.party.filter(func(member): return member.id == "breaker").front()
	for change: int in [-7, 7]:
		for veto: bool in [false, true]:
			var values := {"opening_energy_delta": change, "opening_charge_delta": 2}
			var prepared := BattlePrepareRoom.prepare("opening_energy", ENCOUNTER,
				{"party": party, "modifiers": {"units": {breaker.resource_path: values}}})
			assert_eq(prepared.error, "")
			if not prepared.error.is_empty():
				return
			var entry: BattleEntry = prepared.entry
			entry.initial.units[BREAKER].energy = 20
			entry.initial.units[BREAKER].charge = 0
			if veto:
				Fixture.give_power(entry.catalog, entry.catalog.unit("breaker"), NULLIFY_ENERGY)
			var started := BattleSession.new(entry.initial, entry.catalog).begin()
			assert_eq(started.error, "")
			var rows := started.trace.filter(func(row): return row.kind == "opening_modifier" and row.details.target == BREAKER)
			assert_eq(rows.size(), 1)
			if rows.size() != 1:
				return
			assert_eq(rows[0].details.requested, values)
			assert_eq(rows[0].details.before, {"energy": 20, "charge": 0})
			assert_eq(rows[0].details.after, {"energy": 20 if veto else 20 + change, "charge": 2})
			var changes := started.facts.filter(func(fact): return fact.kind == "energy_changed" and fact.recipient == BREAKER)
			assert_true(changes.is_empty(), "Starting adjustments set opening values without opening an energy response")


func test_admitted_payment_checks_both_resources_before_debiting_either() -> void:
	var entry := _entry()
	for reason: String in ["energy_payment_nullified", "not_enough_resources", ""]:
		var run := Fixture.candidate(entry.initial, entry.catalog)
		var unit: Dictionary = run.table.units[BREAKER]
		unit.energy = 40
		unit.charge = 1 if reason == "not_enough_resources" else 10
		var before_charge: int = unit.charge
		var hp_before: int = run.table.units[BOSS].hp
		if reason == "energy_payment_nullified":
			Fixture.mount(run, BREAKER, BREAKER, NULLIFY_ENERGY)
		# Authored skills currently price one resource. Exercise the resolution handoff with both costs.
		run.begin_action({"kind": "shot", "actor": BREAKER, "skill": "breaker_hit", "selected_target": BOSS})
		run.action.payment = {"energy": 20, "charge": 2}
		var result := BattleResolution.cast_skill(run, CS_AdmittedCast.new(run.action))
		assert_eq(result.error, reason)
		assert_true(result.turn_requests.is_empty())
		var started := run.input_record.facts.filter(func(fact): return fact.kind == "action_started")
		if reason.is_empty():
			assert_eq(started.size(), 1)
			assert_eq(unit.energy, 20)
			assert_eq(unit.charge, before_charge - 2 + 20)
			assert_true(run.table.units[BOSS].hp < hp_before)
		else:
			assert_true(started.is_empty())
			assert_eq(unit.energy, 40)
			assert_eq(unit.charge, before_charge)
			assert_eq(run.table.units[BOSS].hp, hp_before)
