extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 1] Exercise ordered resource operations and a recipient's post-debit damage tier
## @GenChain: [Prepared encounter, skill and equipped Power] -> (submit one action through Session) -> [Actual debit, life loss and synchronous recovery]
## @GenUnit: Return: Order-sensitive outcomes and a repeatable author prediction
## @Invariant: Authority: Expected results from authored rules | LegalPath: Run production admissions and settlement | Never: Mock a write or infer its timing from final HP
## @TestTier: silver
## @TestBasis: 30_BattleRoom/20_Combat/Resolution/README.md#从一招找到本击的顺序

const Fixture := preload("res://tests/support/battle_test_content.gd")
const DEFAULTS := preload("res://10_Content/NewGame/defaults.tres")
const CHARM := preload("res://10_Content/Battle/Powers/return_breath.tres")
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
		"facts": [["energy_changed", -24], ["health_lost", 28], ["energy_changed", 4]], "end": [292, 55, 0]})
	assert_eq(below, {"formula": [36, 2, 86],
		"facts": [["energy_changed", -24], ["health_lost", 57], ["energy_changed", 4]], "end": [263, 40, 0]})
	assert_eq(_breaker_hit(24), {"formula": [0, 3, 86],
		"facts": [["energy_changed", -24], ["health_lost", 86], ["energy_changed", 4]], "end": [234, 4, 0]})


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


func test_opening_applies_signed_energy_and_authored_charge_independently() -> void:
	var party := DEFAULTS.party.map(func(member: CharacterDefinition): return member.resource_path)
	var breaker: CharacterDefinition = DEFAULTS.party.filter(func(member): return member.id == "breaker").front()
	for change: int in [-7, 7]:
		var values := {"opening_energy_delta": change, "opening_charge_delta": 2}
		var prepared := BattlePrepareRoom.prepare("opening_energy", ENCOUNTER,
			{"party": party, "modifiers": {"units": {breaker.resource_path: values}}})
		assert_eq(prepared.error, "")
		if not prepared.error.is_empty():
			return
		var entry: BattleEntry = prepared.entry
		entry.initial.units[BREAKER].energy = 20
		entry.initial.units[BREAKER].charge = 0
		var started := BattleSession.new(entry.initial, entry.catalog).begin()
		assert_eq(started.error, "")
		var rows := started.trace.filter(func(row): return row.kind == "opening_modifier" and row.details.target == BREAKER)
		assert_eq(rows.size(), 1)
		if rows.size() != 1:
			return
		assert_eq(rows[0].details.requested, values)
		assert_eq(rows[0].details.before, {"energy": 20, "charge": 0})
		assert_eq(rows[0].details.after, {"energy": 20 + change, "charge": 2})
		var changes := started.facts.filter(func(fact): return fact.kind == "energy_changed" and fact.recipient == BREAKER)
		assert_true(changes.is_empty(), "Starting adjustments set opening values without opening an energy response")


func test_admitted_inserted_skill_pays_energy_and_earns_charge_after_entry() -> void:
	var entry := _entry()
	var capacity := entry.catalog.unit("breaker").max_charge
	for balances: Array in [[10, 0], [40, 0], [40, capacity - 1]]:
		var run := Fixture.candidate(entry.initial, entry.catalog)
		var unit: Dictionary = run.table.units[BREAKER]
		unit.energy = balances[0]
		unit.charge = balances[1]
		var before_energy: int = unit.energy
		var before_charge: int = unit.charge
		var hp_before: int = run.table.units[BOSS].hp
		BattleTurnState.start_inserted(run.table, BREAKER)
		run.begin_action({"kind": "insertion", "actor": BREAKER, "skill": "breaker_hit", "selected_target": BOSS})
		run.action.payment = {"energy": 20}
		var result := BattleResolution.cast_skill(run, CS_AdmittedCast.new(run.action))
		var payable := before_energy >= 20
		assert_eq(result.error, "" if payable else "not_enough_resources")
		assert_true(result.turn_requests.is_empty())
		var started := run.input_record.facts.filter(func(fact): return fact.kind == "action_started")
		if payable:
			assert_eq(started.size(), 1)
			assert_eq(unit.energy, 20)
			assert_eq(unit.charge, mini(before_charge + 20, capacity))
			assert_true(run.table.units[BOSS].hp < hp_before)
		else:
			assert_true(started.is_empty())
			assert_eq(unit.energy, before_energy)
			assert_eq(unit.charge, before_charge)
			assert_eq(run.table.units[BOSS].hp, hp_before)


func _cost_power(id: String) -> BattlePowerDefinition:
	var power := BattlePowerDefinition.new()
	power.id = id
	power.display_name = id
	return power


func test_forged_counter_selection_and_queued_ultimate_preserve_the_payable_instance() -> void:
	var entry := _entry()
	var fixed := entry.catalog.unit("boss").counter_skill
	var forged := Fixture.damage_skill("other_equipped_ultimate", 1, 100)
	forged.skill_type = "ultimate"
	forged.power_cost = fixed.power_cost
	Fixture.equip(entry.catalog, entry.catalog.unit("boss"), forged)
	assert_eq(entry.catalog.validation_error(), "")
	var run := Fixture.candidate(entry.initial, entry.catalog)
	var held := Fixture.mount(run, BOSS, BOSS, fixed.power_cost)
	BattleTurnState.start_inserted(run.table, BOSS)
	var turn := BattleTurnState.active(run.table)
	var origin := {"kind": "turn_finished", "source": BOSS}
	turn.merge({"status": BattleTurnState.OPEN, "request_id": "test/counter", "counter_source": origin}, true)
	var request := {"kind": "insertion", "actor": BOSS, "skill": forged.id, "selected_target": BREAKER,
		"request_id": turn.request_id, "counter_source": origin}
	var admission := Progress_AdmitSkillAction.new(SkillActionValidator.new(entry.catalog))
	var original_units: Dictionary = run.table.units.duplicate(true)
	var original_facts := run.input_record.facts.size()
	run.begin_action(request)
	assert_eq(admission.check_active(run).error, "wrong_counter_skill")
	run.end_action()
	request.skill = fixed.id
	run.begin_action(request)
	assert_eq(admission.check_active(run).error, "")
	assert_eq(run.action.payment.power_instance_id, held.after.instance_id)
	run.end_action()

	# Even an equipped and affordable U presented directly to the derived queue must be refused.
	var derived := DA_Request.new(BOSS, forged.id, BREAKER, {}, "")
	run.execution.submit_action(run, "test", derived)
	run.execution.settle(run, FlowManager_DerivedActions.task(run))
	assert_eq(run.failure, "")
	var decisions := run.input_record.trace.filter(func(row): return row.kind == "request_checked")
	assert_eq(decisions.map(func(row): return [row.details.accepted, row.details.reason]), [[false, "wrong_skill_route"]])
	assert_eq(run.table.units, original_units)
	assert_eq(run.input_record.facts.size(), original_facts)
	var invalid := Fixture.damage_skill("invalid_ultimate_request", 1, 1)
	invalid.effects.append(Fixture.operation("request_action", "action.selected_target", {}, forged))
	entry.catalog.add_skill(invalid)
	var error := entry.catalog.validation_error()
	assert_true(forged.id in error and "大招" in error, error)


func test_skill_only_power_reference_collects_its_dependencies_and_requires_a_unit_mount() -> void:
	var entry := _entry()
	var linked := _cost_power("linked_to_cost")
	var price := Fixture.event_power("cost_with_reference", "turn_started", "target", [],
		[Fixture.operation("apply_power", "power.holder", {}, linked)])
	var skill := Fixture.damage_skill("power_priced", 1, 10)
	skill.power_cost = price
	entry.catalog.add_skill(skill)
	assert_eq(entry.catalog.power(price.id), price)
	assert_eq(entry.catalog.power(linked.id), linked)
	assert_eq(entry.catalog.validation_error(), "")
	price.mount_location = "action"
	assert_ne(entry.catalog.validation_error(), "")


func test_player_price_requires_self_applied_unit_instance_and_spends_all_its_layers() -> void:
	var ally := "a:medic"
	for separate_sources: bool in [false, true]:
		var entry := _entry()
		var price := _cost_power("three_layer_cost")
		price.max_layers = 3
		price.initial_layers = 3
		price.per_source = separate_sources
		var skill := Fixture.damage_skill("spend_three_layers", 1, 5)
		skill.energy_cost = 6
		skill.power_cost = price
		Fixture.equip(entry.catalog, entry.catalog.unit("breaker"), skill)
		var setup := Fixture.candidate(entry.initial, entry.catalog)
		var others := Fixture.mount(setup, ally, ally, price)
		var foreign := Fixture.mount(setup, BREAKER, ally, price)
		assert_eq(entry.catalog.validation_error(), "")
		var session := BattleSession.new(setup.table, entry.catalog)
		var opened := session.begin()
		assert_true(opened.state.units[BREAKER].energy >= skill.energy_cost)
		assert_true(opened.player_options[BREAKER].skill_1.targets.is_empty())
		assert_true(price.display_name in opened.player_options[BREAKER].skill_1.tooltip)
		var denied := session.submit(BattleIntent.action(opened.window, BREAKER, skill.id, BOSS))
		assert_ne(denied.error, "")
		assert_eq(session.checkpoint(), opened.state)
		var own := Fixture.mount(setup, BREAKER, BREAKER, price)
		session = BattleSession.new(setup.table, entry.catalog)
		opened = session.begin()
		assert_true(BOSS in opened.player_options[BREAKER].skill_1.targets)
		var paid := session.submit(BattleIntent.action(opened.window, BREAKER, skill.id, BOSS))
		assert_eq(paid.error, "")
		var costs := paid.facts.filter(func(f): return f.kind == "power_changed" and f.get("reason") == "skill_cost")
		assert_eq(costs.size(), 1)
		if costs.size() != 1:
			return
		assert_eq(costs[0].power_instance_id, own.after.instance_id)
		assert_eq([costs[0].before.layers, costs[0].after, costs[0].skill], [3, {}, skill.id])
		assert_false(paid.state.units[BREAKER].powers.has(own.key))
		assert_eq(paid.state.units[ally].powers[others.key], others.after)
		if separate_sources:
			assert_eq(paid.state.units[BREAKER].powers[foreign.key], foreign.after)


func test_mixed_price_is_atomic_and_paid_instance_leaves_before_energy_response() -> void:
	var entry := _entry()
	var heal := Fixture.operation("restore_health", "power.holder", {"power_percent": 100})
	var price := Fixture.event_power("payment_listener", "energy_changed", "target", [], [heal])
	var skill := Fixture.damage_skill("pay_energy_and_power", 1, 5)
	skill.energy_cost = 20
	skill.power_cost = price
	Fixture.equip(entry.catalog, entry.catalog.unit("breaker"), skill)
	assert_eq(entry.catalog.validation_error(), "")
	for balance: int in [19, 20]:
		var setup := Fixture.candidate(entry.initial, entry.catalog)
		setup.table.units[BREAKER].merge({"hp": 1, "energy": balance, "charge": 0}, true)
		var held := Fixture.mount(setup, BREAKER, BREAKER, price)
		var session := BattleSession.new(setup.table, entry.catalog)
		var opened := session.begin()
		var option: Dictionary = opened.player_options[BREAKER].skill_1
		assert_eq(BOSS in option.targets, balance == 20)
		assert_eq(option.energy_cost, 20)
		if balance == 19:
			assert_ne(session.submit(BattleIntent.action(opened.window, BREAKER, skill.id, BOSS)).error, "")
			assert_eq(session.checkpoint(), opened.state)
			continue
		assert_ne(session.submit(BattleIntent.action(opened.window, BREAKER, skill.id, BREAKER)).error, "")
		assert_eq(session.checkpoint(), opened.state)
		var cast := session.submit(BattleIntent.action(opened.window, BREAKER, skill.id, BOSS))
		assert_eq(cast.error, "")
		var actual := cast.facts.filter(func(f): return f.get("reason") == "skill_cost" \
			or (f.kind == "energy_changed" and f.recipient == BREAKER) or f.kind == "action_started")
		assert_eq(actual.map(func(f): return f.kind), ["power_changed", "energy_changed", "action_started"])
		if actual.size() != 3:
			return
		assert_eq(actual[0].action_id, actual[2].action_id)
		assert_eq(actual[0].power_instance_id, held.after.instance_id)
		assert_eq(actual[1].actual_energy, -20)
		var unit: Dictionary = cast.state.units[BREAKER]
		assert_eq([unit.energy, unit.charge, unit.hp], [0, 20, 1])
		assert_false(cast.facts.any(func(f): return f.kind in ["power_expired", "health_restored"]))
		Fixture.change_energy(setup, BREAKER, BREAKER, -20)
		assert_true(setup.table.units[BREAKER].hp > 1, "The same energy debit triggers healing while mounted")


func test_refresh_between_admission_and_cast_rejects_the_stale_payment() -> void:
	var entry := _entry()
	var price := _cost_power("refreshable_cost")
	var skill := Fixture.damage_skill("quoted_before_refresh", 1, 100)
	skill.power_cost = price
	skill.energy_cost = 20
	Fixture.equip(entry.catalog, entry.catalog.unit("breaker"), skill)
	var run := Fixture.candidate(entry.initial, entry.catalog)
	var original := Fixture.mount(run, BREAKER, BREAKER, price)
	run.begin_action({"kind": "shot", "actor": BREAKER, "skill": skill.id, "selected_target": BOSS})
	var admission := Progress_AdmitSkillAction.new(SkillActionValidator.new(entry.catalog))
	assert_eq(admission.check_active(run).error, "")
	assert_eq(run.action.payment.power_instance_id, original.after.instance_id)
	var refreshed := Fixture.mount(run, BREAKER, BREAKER, price)
	assert_eq(original.key, refreshed.key)
	assert_ne(original.after.instance_id, refreshed.after.instance_id)
	var units_before: Dictionary = run.table.units.duplicate(true)
	var facts_before := run.input_record.facts.size()
	var result := BattleResolution.cast_skill(run, CS_AdmittedCast.new(run.action))
	assert_eq(result.error, "missing_power_cost")
	assert_eq(run.table.units, units_before)
	assert_eq(run.input_record.facts.size(), facts_before)


func test_two_derived_requests_compete_for_one_self_applied_power_at_delivery() -> void:
	var entry := _entry()
	var price := _cost_power("derived_cost")
	var child := Fixture.damage_skill("paid_follow", 1, 5)
	child.power_cost = price
	child.energy_cost = 7
	var parent := Fixture.damage_skill("request_paid_follow_twice", 1, 5)
	for index in 2:
		parent.effects.append(Fixture.operation("request_action", "action.selected_target", {}, child))
	Fixture.equip(entry.catalog, entry.catalog.unit("breaker"), parent)
	Fixture.give_power(entry.catalog, entry.catalog.unit("breaker"), price)
	assert_eq(entry.catalog.validation_error(), "")
	var cast := _cast(entry, BREAKER, parent.id, BOSS)
	var checked := cast.trace.filter(func(row): return row.kind == "request_checked")
	assert_eq(checked.map(func(row): return [row.details.accepted, row.details.reason]), [[true, ""], [false, "missing_power_cost"]])
	var started := cast.facts.filter(func(f): return f.kind == "action_started" and f.skill == child.id)
	var paid := cast.facts.filter(func(f): return f.get("reason") == "skill_cost")
	assert_eq([started.size(), paid.size()], [1, 1])
	if started.size() == 1 and paid.size() == 1:
		assert_eq(paid[0].action_id, started[0].action_id)
	var unit: Dictionary = cast.state.units[BREAKER]
	assert_eq([unit.energy, unit.charge], [entry.initial.units[BREAKER].energy - 7, 7])
