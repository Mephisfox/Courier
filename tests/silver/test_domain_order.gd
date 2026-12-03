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
const ENCOUNTER := "res://10_Content/Battle/Encounters/regular.tres"
const MEDIC := "a:medic"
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


func _energy_order(amounts: Array[int]) -> Array:
	var entry := _entry()
	if entry == null:
		return []
	var skill := BattleSkill.new()
	skill.id = "ordered_resource_changes"
	skill.display_name = "精力收支"
	skill.target_rule = BattleSkill.Target.SELF
	for amount in amounts:
		skill.effects.append(Fixture.operation("change_energy", "action.actor", {"amount": amount}))
	Fixture.equip(entry.catalog, entry.catalog.unit("medic"), skill)
	assert_eq(entry.catalog.validation_error(), "")
	var start: Dictionary = entry.initial.units[MEDIC]
	start.max_energy = 100
	start.energy = 90
	start.charge = 0
	var update := _cast(entry, MEDIC, skill.id, MEDIC)
	if not update.error.is_empty():
		return []
	var amounts_written: Array[int] = []
	for fact in update.facts:
		if fact.kind == "energy_changed" and fact.recipient == MEDIC:
			amounts_written.append(fact.actual_energy)
	var unit: Dictionary = update.state.units[MEDIC]
	return [unit.energy, unit.charge, amounts_written]


func test_reversing_resource_operations_changes_capped_writes_and_charge() -> void:
	var gain_first := _energy_order([18, -20])
	var spend_first := _energy_order([-20, 18])
	assert_eq(gain_first, [80, 30, [10, -20]])
	assert_eq(spend_first, [88, 38, [-20, 18]])
	print("DOMAIN ORDER final energy, charge, actual writes: gain first ", gain_first, ", spend first ", spend_first)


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
		return record.kind == "power_trigger_marked" and record.details.reaction_id == "return_breath")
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
	assert_eq(not Fixture.starting_power(unit, "exhaustion").is_empty(), start_energy == 24)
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
	print("DOMAIN ORDER breaker_hit + return_charm: initial 75 ", above, ", initial 60 ", below)


func test_prediction_breaker_hit_at_depletion_with_return_charm() -> void:
	var depleted := _breaker_hit(24)
	assert_eq(depleted, {"formula": [0, 3, 86],
		"facts": [["energy_changed", -24], ["health_lost", 86]], "end": [234, 0, 24]})
	print("AUTHOR PROBE breaker_hit + return_charm + exhaustion: initial 24 ", depleted)


func test_unsettled_share_cannot_enter_health_writes() -> void:
	var entry := _entry()
	if entry == null:
		return
	var run := Fixture.candidate(entry.initial, entry.catalog)
	var shares: Array[DD_Share] = [DD_Share.new("unpaid/share/1", BOSS, "enemy", {}, 1, 1)]
	var debits := Flow_DamageSettlement.EnergyPass.new()
	assert_true(debits.complete(run, shares).is_empty())
	assert_true("unpaid/share/1" in run.failure)
	assert_eq(run.input_record.facts, [])
	assert_eq(run.table, entry.initial)


func test_failed_nested_damage_restores_parent_hit_and_event_scopes() -> void:
	var entry := _entry()
	if entry == null:
		return
	var power := BattlePowerDefinition.new()
	power.id = "repeat_loss"
	power.display_name = "repeat loss"
	power.reactions = [Fixture.reaction("repeat", "health_lost", "target", [],
		[Fixture.operation("deal_damage", "power.holder", {"power_percent": 100})])]
	entry.catalog.add_power(power)
	assert_eq(entry.catalog.validation_error(), "")
	var run := Fixture.candidate(entry.initial, entry.catalog)
	Fixture.mount(run, BOSS, BOSS, power)
	var parent := Flow_DamageSettlement.begin(run, DD_Request.for_turn(BREAKER, BOSS, 10))
	assert_true(parent != null)
	if parent == null:
		return
	# Admit the first response and reject the response inside its child hit.
	run.limits.used = Ctx_ResolutionLimits.MAX_WORK - 1
	var result := FlowManager_DealDamage.settle(run, DD_Request.for_turn(BREAKER, BOSS, 100))
	assert_eq(result, "")
	assert_false(run.failure.is_empty())
	assert_eq(run.input_record.trace.filter(func(row): return row.kind == "damage_written").size(), 2)
	assert_eq(run.input_record.trace.filter(func(row): return row.kind == "resolution_limit").size(), 1)
	assert_true(run.input_record.facts.filter(func(fact): return fact.kind == "damage_finished").is_empty())
	assert_eq(run.current_event_id(), "")
	assert_eq(run.current_damage_id(), parent.id)
	assert_eq(Flow_DamageSettlement.finish(run, parent), "")
	assert_eq(run.current_damage_id(), "")
