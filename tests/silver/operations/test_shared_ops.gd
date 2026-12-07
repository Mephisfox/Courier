extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 2] Prove shared Op admission, independent effects and settlement order in real rooms
## @GenChain: [Loaded room and one changed operation] -> (mount, cast, reverse entries or expire) -> [Comparable receipts and facts]
## @GenUnit: Return: Measured ablations and ordering regressions
## @Invariant: Authority: Expected combat results | LegalPath: Exercise production stages and catalog admission | Never: Implement a second formula
## @TestTier: silver
## @TestBasis: 30_BattleRoom/20_Combat/Resolution/README.md#加一条-op

const F := preload("res://tests/support/battle_test_content.gd")
const PANEL := preload("res://tests/fixtures/shared_ops/panel.tres")
const WAVE := preload("res://tests/fixtures/shared_ops/wave.tres")
const CHARM := preload("res://10_Content/Battle/Powers/return_breath.tres")
const COVER := preload("res://10_Content/Battle/Powers/guard_cover.tres")
const CHARGE_SKILL := preload("res://tests/fixtures/shared_ops/charge_skill.tres")
const CHARGE_POWER := preload("res://tests/fixtures/shared_ops/charge_power.tres")
const HOLDER := "a:striker"
const ENEMY := "e:boss"


class FlatAttackBonus extends BattleOperationSpec:
	func _init() -> void:
		super("fixture_flat_attack", "read_attack")


class FlatAttackContribution:
	static var spec_type: Script = FlatAttackBonus

	static func contribution(_spec: BattleOperationSpec) -> int:
		return 7


func _editor_field(spec: BattleOperationSpec, field: String) -> Dictionary:
	for property: Dictionary in spec.get_property_list():
		if property.name == field and int(property.usage) & PROPERTY_USAGE_EDITOR:
			return property
	return {}


func test_formula_spending_matches_inspector_and_catalog() -> void:
	var entry := _room()
	var panel := PANEL.duplicate(true) as BattlePowerDefinition
	var attack := panel.operations[0] as OpModifyAttack
	entry.catalog.add_power(panel)
	assert_true(_editor_field(attack, "form_spend_when").is_empty())
	assert_eq(COVER.operations[0].get("form_spend_when"), "adopted")
	assert_eq(CHARM.operations[0].get("form_spend_when"), "triggered")
	assert_eq(entry.catalog.validation_error(), "")
	attack.spend_when = "triggered"
	attack.spend_layers = 1
	var error := entry.catalog.validation_error()
	for detail: String in [panel.id, "modify_attack", "read_attack", "spend_when", "triggered"]:
		assert_true(detail in error, error)


func test_two_verbs_at_read_attack_in_either_registration_order() -> void:
	var regular: Dictionary = Resolve_Attack.OPENING.operations
	var extra := {"fixture_flat_attack": {"implementation": FlatAttackContribution, "spending": ["none"]}}
	var entry := _room()
	var run := F.candidate(entry.initial, entry.catalog)
	var regular_bonus := OpModifyAttack.new()
	regular_bonus.bonus = 10
	var power := BattlePowerDefinition.new()
	power.id = "two_attack_verbs"
	power.display_name = power.id
	power.operations = [regular_bonus, FlatAttackBonus.new()]
	F.mount(run, HOLDER, HOLDER, power)
	run.table.units[HOLDER].base_attack = 50
	for bindings: Dictionary in [regular.merged(extra), extra.merged(regular)]:
		Resolve_Attack.OPENING.operations = bindings
		for spec in power.operations:
			assert_eq(spec.get("form_timing"), "read_attack")
			assert_true(bool(_editor_field(spec, "form_timing").get("usage", 0) & PROPERTY_USAGE_READ_ONLY))
			assert_true(_editor_field(spec, "form_spend_layers").is_empty())
		assert_eq(entry.catalog.validation_error(), "")
		var attack := Resolve_Attack.for_heal(run, HOLDER)
		assert_eq(attack.value, 67)
		assert_eq(attack.reading.contributions.map(func(row): return [row.operation, row.value]),
			[["modify_attack", 10], ["fixture_flat_attack", 7]])
	Resolve_Attack.OPENING.operations = regular


func _room() -> BattleEntry:
	var defaults := load("res://10_Content/NewGame/defaults.tres") as NewGameDefaults
	var party := defaults.party.map(func(member): return member.resource_path)
	var prepared := BattlePrepareRoom.prepare("op_ablation", "res://10_Content/Battle/Encounters/regular.tres", {"party": party})
	assert_eq(prepared.error, "")
	return prepared.entry


func _omit(entries: Array[BattleOperationSpec], verb: String) -> void:
	for spec in entries.duplicate():
		if spec.op == verb:
			entries.erase(spec)


func _read_panel(run: BattleCandidate) -> Array:
	var unit: Dictionary = run.table.units[HOLDER]
	var hp_before: int = unit.hp
	F.damage(run, DD_Request.for_turn(HOLDER, HOLDER, 100))
	var lost: int = hp_before - unit.hp
	var healed := F.heal(run, HOLDER, HOLDER, 100)
	var attack := run.input_record.trace.filter(func(row): return row.kind == "damage_inputs_prepared")
	var defense := run.input_record.trace.filter(func(row): return row.kind == "damage_formula_inputs")
	if attack.is_empty() or defense.is_empty():
		return []
	return [attack.back().details.effective_attack, defense.back().details.effective_defense, lost, healed.actual]


func test_each_panel_op_ablation_reversal_and_expiry() -> void:
	var expected := {"all": [60, 50, 50, 90], "modify_attack": [50, 50, 41, 75],
		"modify_defense": [60, 0, 75, 90], "modify_damage_taken": [60, 50, 40, 90],
		"modify_healing_received": [60, 50, 50, 60]}
	for omitted: String in expected:
		for reverse in ([false, true] if omitted == "all" else [false]):
			var entry := _room()
			var power := PANEL.duplicate(true) as BattlePowerDefinition
			power.id = "%s_%s" % [omitted, reverse]
			power.duration_clock = "turn_finish"
			power.duration = 1
			_omit(power.operations, omitted)
			if reverse:
				power.operations.reverse()
			var run := F.candidate(entry.initial, entry.catalog)
			run.table.units[HOLDER].merge({"base_attack": 50, "base_defense": 0, "hp": 500,
				"max_hp": 1000, "energy": 0}, true)
			F.mount(run, HOLDER, HOLDER, power)
			assert_eq(entry.catalog.validation_error(), "")
			var active := _read_panel(run)
			assert_eq(active, expected[omitted])
			var due := Resolve_PowerClock.capture(run, [HOLDER], "turn_finish")
			run.execution.settle(run, FlowManager_PowerLifecycle.tick_task(run, due, "fixture"))
			var expired := _read_panel(run)
			assert_eq(expired, [50, 0, 50, 50])


func test_cast_op_ablation_and_reversed_inspector_order() -> void:
	var charm := CHARM.operations[0] as OpChangeEnergy
	var expected := {"all": [4, 10, 25], "change_energy": [0, 10, 25],
		"restore_health": [4, 0, 25], "deal_damage": [4, 10, 0]}
	for omitted: String in expected:
		var first: Array = []
		for reverse in ([false, true] if omitted == "all" else [false]):
			var entry := _room()
			var wave := WAVE.duplicate(true) as BattleSkill
			var gain := wave.effects.filter(func(op): return op is OpChangeEnergy)[0] as OpChangeEnergy
			assert_eq(gain.get_script(), charm.get_script())
			assert_eq(gain.operands(), charm.operands())
			_omit(wave.effects, omitted)
			if reverse:
				wave.effects.reverse()
			entry.catalog.add_skill(wave)
			assert_eq(entry.catalog.validation_error(), "")
			var run := F.candidate(entry.initial, entry.catalog)
			run.table.units[HOLDER].merge({"base_attack": 50, "energy": 0, "hp": 20}, true)
			var enemy: Dictionary = run.table.units[ENEMY]
			enemy.energy = 0
			var hp: int = enemy.hp
			run.begin_action({"kind": "shot", "actor": HOLDER, "skill": wave.id, "selected_target": ENEMY})
			run.execution.settle(run, FlowManager_CastSkill.effects_task(run, wave))
			var values := [run.table.units[HOLDER].energy, run.table.units[HOLDER].hp - 20, hp - enemy.hp]
			assert_eq(values, expected[omitted])
			var facts := run.input_record.facts.map(func(f): return [f.kind, f.get("recipient", ""),
				f.get("actual_damage", 0), f.get("actual_energy", 0), f.get("actual_healing", 0)])
			if reverse:
				assert_eq(facts, first)
			else:
				first = facts


func test_delete_share_op_keeps_other_guard_and_base_damage() -> void:
	for enabled in [false, true]:
		var entry := _room()
		var one := COVER.duplicate(true) as BattlePowerDefinition
		one.id = "first_guard"
		if not enabled:
			_omit(one.operations, "share_damage")
		var run := F.candidate(entry.initial, entry.catalog)
		var mount := F.mount(run, HOLDER, "a:guard", one)
		F.mount(run, HOLDER, "a:medic", COVER)
		run.table.units[ENEMY].base_attack = 100
		F.damage(run, DD_Request.new(ENEMY, HOLDER, 10, 0))
		var hits := run.input_record.facts.filter(func(f): return f.kind == "hit")
		assert_eq(hits.map(func(f): return f.recipient), ["a:guard", "a:medic"] if enabled else [HOLDER, "a:medic"])
		assert_eq(hits.map(func(f): return f.base_damage), [5, 5])
		var powers: Dictionary = run.table.units[HOLDER].powers
		assert_eq(powers.size(), 0 if enabled else 1)
		if not enabled:
			assert_eq(powers[mount.key].layers, 1)


func test_charm_ablation_and_independent_action_claims() -> void:
	for enabled in [false, true]:
		var entry := _room()
		var power := CHARM.duplicate(true) as BattlePowerDefinition
		if not enabled:
			power.operations.clear()
		var run := F.candidate(entry.initial, entry.catalog)
		var unit: Dictionary = run.table.units[HOLDER]
		unit.merge({"energy": 10, "hp": 300, "max_hp": 300}, true)
		run.table.units[ENEMY].base_attack = 30
		var mount := F.mount(run, HOLDER, HOLDER, power)
		run.begin_action({"kind": "enemy", "actor": ENEMY, "selected_target": HOLDER, "skill": "probe"})
		F.damage(run, DD_Request.new(ENEMY, HOLDER, 0, 0))
		assert_eq(unit.powers[mount.key].layers, 3)
		for hit in 2:
			F.damage(run, DD_Request.new(ENEMY, HOLDER, 100, 0))
		assert_eq(unit.powers[mount.key].layers, 2 if enabled else 3)
		assert_eq(unit.energy, 14 if enabled else 10)
		assert_eq(run.input_record.trace.filter(func(row): return row.kind == "power_trigger_marked").size(), int(enabled))


func test_expiry_timing_round_trip_preserves_authored_response_restrictions() -> void:
	var power := BattlePowerDefinition.new()
	power.duration_clock = "round_finish"
	power.duration = 1
	var gain := OpChangeEnergy.new()
	gain.timing = "health_lost"
	gain.target = "power.holder"
	power.op_list = [gain]
	for restriction: Dictionary in [{"scope": "target"}, {"target": "event.recipient"},
			{"once_per": "action"}, {"conditions": CHARM.operations[0].conditions}]:
		var field: String = restriction.keys()[0]
		var original: Variant = gain.get(field)
		gain.set(field, restriction[field])
		var before := gain.describe()
		var timings: String = _editor_field(gain, "form_timing").get("hint_string", "")
		assert_false("power_expired" in timings.split(","), field)
		gain.set("form_timing", "power_expired")
		assert_eq(gain.describe(), before, field)
		gain.set(field, original)

	gain.get_property_list()
	gain.set("form_timing", "power_expired")
	assert_eq([gain.timing, gain.scope, gain.target], ["power_expired", "expired_instance", "power.holder"])
	assert_eq(Validate_Operation.error(gain, power), "")
	gain.set("form_timing", "health_lost")
	assert_eq([gain.timing, gain.scope, gain.target], ["health_lost", "field", "power.holder"])


func test_distinct_requests_at_one_fact_diagnose_both_orders() -> void:
	var entry := _room()
	var skill := entry.catalog.skill("single")
	var other := entry.catalog.skill("breaker_single")
	var rule := F.event_power("fifo", "action_finished", "source", [], [
		F.operation("request_action", "event.selected_target", {}, skill),
		F.operation("request_action", "event.selected_target", {}, other)])
	entry.catalog.add_power(rule)
	for reverse in [false, true]:
		if reverse:
			rule.operations.reverse()
		var message := entry.catalog.validation_error()
		assert_true(rule.id in message and "action_finished" in message and "顺序" in message, message)



func test_charge_skill_and_loss_response_share_signed_and_bounded_writes() -> void:
	var author_skill := CHARGE_SKILL.effects[0] as OpChangeCharge
	var author_power := CHARGE_POWER.operations[0] as OpChangeCharge
	assert_eq(author_skill.get_script(), author_power.get_script())
	assert_eq(author_skill.amount, 2)
	assert_eq(author_power.amount, 2)
	var capacity := _room().catalog.unit("striker").max_charge
	for pair in [[2, 0], [2, capacity - 1], [-2, 1]]:
		for enabled in [false, true]:
			var skill_entry := _room()
			var skill := CHARGE_SKILL.duplicate(true) as BattleSkill
			var point := skill.effects[0] as OpChangeCharge
			point.amount = pair[0]
			skill.effects.append(F.operation("restore_health", "action.selected_target", {"power_percent": 10}))
			if not enabled:
				_omit(skill.effects, "change_charge")
			F.equip(skill_entry.catalog, skill_entry.catalog.unit("striker"), skill)
			skill_entry.initial.units[HOLDER].charge = pair[1]
			skill_entry.initial.units[HOLDER].hp = 10
			assert_eq(skill_entry.catalog.validation_error(), "")
			var session := BattleSession.new(skill_entry.initial, skill_entry.catalog)
			var opening := session.begin()
			assert_eq(opening.error, "")
			var update := session.submit(BattleIntent.action(session.current_opportunity(), HOLDER, skill.id, HOLDER))
			assert_eq(update.error, "")
			if not update.error.is_empty():
				return
			var expected := clampi(pair[1] + pair[0], 0, capacity) if enabled else int(pair[1])
			assert_eq(update.state.units[HOLDER].charge, expected, "skill charge")
			assert_true(update.state.units[HOLDER].hp > 10, "removing charge preserves healing")
			var power_entry := _room()
			var power := CHARGE_POWER.duplicate(true) as BattlePowerDefinition
			(power.operations[0] as OpChangeCharge).amount = pair[0]
			if not enabled:
				_omit(power.operations, "change_charge")
			var hit := F.damage_skill("charge_response_hit", 1, 100)
			hit.target_rule = BattleSkill.Target.ALLY
			F.equip(power_entry.catalog, power_entry.catalog.unit("breaker"), hit)
			F.give_power(power_entry.catalog, power_entry.catalog.unit("striker"), power)
			power_entry.initial.units[HOLDER].charge = pair[1]
			power_entry.initial.units[HOLDER].energy = 0
			assert_eq(power_entry.catalog.validation_error(), "")
			session = BattleSession.new(power_entry.initial, power_entry.catalog)
			opening = session.begin()
			update = session.submit(BattleIntent.action(session.current_opportunity(), "a:breaker", hit.id, HOLDER))
			assert_eq(update.error, "")
			if not update.error.is_empty():
				return
			assert_true(update.facts.any(func(f): return f.kind == "health_lost" and f.recipient == HOLDER))
			assert_eq(update.state.units[HOLDER].charge, expected, "Power charge")


func test_insufficient_energy_rejects_paid_cast_and_allows_free_cast() -> void:
	var entry := _room()
	var medic := "a:medic"
	var costly := entry.catalog.unit("medic").equipped_skill("skill_2")
	var free := entry.catalog.unit("medic").equipped_skill("skill_1")
	entry.initial.units[medic].energy = 0
	var session := BattleSession.new(entry.initial, entry.catalog)
	var opening := session.begin()
	assert_eq(opening.error, "")
	assert_true(opening.state.units[medic].energy < costly.energy_cost)
	assert_true(opening.player_options[medic].skill_2.targets.is_empty())
	var checkpoint := session.checkpoint()
	var submitted := session.submit(BattleIntent.action(session.current_opportunity(), medic, costly.id, medic))
	assert_ne(submitted.error, "")
	assert_eq(session.checkpoint(), checkpoint)
	assert_true(submitted.facts.is_empty())
	assert_eq(free.energy_cost, 0)
	assert_true(ENEMY in opening.player_options[medic].skill_1.targets)
	assert_eq(session.submit(BattleIntent.action(session.current_opportunity(), medic, free.id, ENEMY)).error, "")


func test_loss_response_keeps_its_action_use_until_it_has_a_unit_target() -> void:
	var entry := _room()
	var run := F.candidate(entry.initial, entry.catalog)
	var power := CHARM.duplicate(true) as BattlePowerDefinition
	power.id = "recover_loss_recipient"
	power.initial_layers = 2
	power.operations[0].scope = "field"
	power.operations[0].target = "event.recipient"
	var mount := F.mount(run, HOLDER, HOLDER, power)
	assert_eq(entry.catalog.validation_error(), "")
	var holder: Dictionary = run.table.units[HOLDER]
	holder.merge({"hp": 100, "energy": 0, "base_defense": 0}, true)
	var guard: Dictionary = run.table.units["a:guard"]
	guard.merge({"hp": 1, "energy": 0, "base_defense": 0}, true)
	run.table.units[ENEMY].base_attack = 10
	run.begin_action({"kind": "enemy", "actor": ENEMY, "selected_target": "a:guard", "skill": "probe"})

	F.damage(run, DD_Request.new(ENEMY, "a:guard", 100, 0))
	assert_eq(guard.hp, 0)
	assert_eq(holder.powers[mount.key].layers, 2)
	assert_true(run.action.claimed_operations.is_empty())
	assert_true(holder.powers[mount.key].triggers.is_empty())
	var rejected := run.input_record.trace.filter(func(row):
		return row.kind == "reaction_ineligible" and row.details.get("power_id") == power.id)
	assert_true(rejected.any(func(row): return row.details.reason == "target_unavailable"))

	for hit in 2:
		F.damage(run, DD_Request.new(ENEMY, HOLDER, 100, 0))
		assert_eq(holder.energy, 4)
		assert_eq(holder.powers[mount.key].layers, 1)
	assert_eq(run.failure, "")


func test_group_response_accepts_survivors_on_a_defeated_recipients_side() -> void:
	var entry := _room()
	var run := F.candidate(entry.initial, entry.catalog)
	var power := CHARM.duplicate(true) as BattlePowerDefinition
	power.id = "recover_loss_recipient_group"
	power.operations[0].scope = "field"
	power.operations[0].target = "event.recipient"
	power.operations[0].distribution = BattleOperationSpec.Distribution.GROUP
	var mount := F.mount(run, HOLDER, HOLDER, power)
	assert_eq(entry.catalog.validation_error(), "")
	run.table.units[HOLDER].energy = 0
	run.table.units["a:guard"].merge({"hp": 1, "energy": 0, "base_defense": 0}, true)
	run.table.units[ENEMY].base_attack = 10
	run.begin_action({"kind": "enemy", "actor": ENEMY, "selected_target": "a:guard", "skill": "probe"})
	F.damage(run, DD_Request.new(ENEMY, "a:guard", 100, 0))
	assert_eq(run.table.units["a:guard"].hp, 0)
	assert_eq(run.table.units[HOLDER].energy, 4)
	assert_eq(run.table.units[HOLDER].powers[mount.key].layers, 2)
	assert_eq(run.failure, "")


func test_full_energy_still_claims_and_spends_the_last_recovery_layer() -> void:
	var entry := _room()
	var run := F.candidate(entry.initial, entry.catalog)
	var unit: Dictionary = run.table.units[HOLDER]
	unit.energy = unit.max_energy
	unit.charge = 0
	unit.base_defense = 0
	unit.hp = unit.max_hp
	run.table.units[ENEMY].base_attack = 30
	var charm := CHARM.duplicate(true) as BattlePowerDefinition
	charm.initial_layers = 1
	var mount := F.mount(run, HOLDER, HOLDER, charm)
	run.begin_action({"kind": "enemy", "actor": ENEMY, "selected_target": HOLDER, "skill": "probe"})
	F.damage(run, DD_Request.new(ENEMY, HOLDER, 100, 0))
	var attempts := run.input_record.trace.filter(func(row): return row.kind == "operation" and row.operation_source.get("power_id") == charm.id)
	assert_eq(attempts.size(), 1)
	if attempts.size() == 1:
		assert_eq(attempts[0].details.visits.map(func(write): return [write.requested, write.actual]), [[4, 0]])
		var origin: Dictionary = attempts[0].operation_source
		assert_eq([origin.reaction_id, str(origin.reaction_name), origin.power_instance_id, origin.reaction_index],
			["change_energy", "OpChangeEnergy", mount.after.instance_id, 0])
		var steps := run.input_record.trace.filter(func(row):
			return row.cause_id == attempts[0].cause_id and row.kind in [
				"power_trigger_marked", "power_use_consumed", "effect_target", "operation"])
		assert_eq(steps.map(func(row): return row.kind),
			["power_trigger_marked", "power_use_consumed", "effect_target", "operation"])
	assert_false(unit.powers.has(mount.key))
	assert_eq(unit.charge, 0)

	# Reinstall after the last layer was spent. The current Action has already used this Op.
	F.mount(run, HOLDER, HOLDER, charm)
	unit.energy = 0
	F.damage(run, DD_Request.new(ENEMY, HOLDER, 100, 0))
	assert_eq(unit.energy, 0)
	assert_eq(unit.powers.get(mount.key, {}).get("layers"), 1)
	run.end_action()
	run.begin_action({"kind": "enemy", "actor": ENEMY, "selected_target": HOLDER, "skill": "probe"})
	F.damage(run, DD_Request.new(ENEMY, HOLDER, 100, 0))
	assert_eq(unit.energy, 4)
	assert_false(unit.powers.has(mount.key))
	assert_eq(run.failure, "")


func test_damage_multipliers_require_a_known_factor_group_for_order_sensitive_pairs() -> void:
	for explicit_group in [false, true]:
		for reverse in [false, true]:
			var entry := _room()
			var first := OpModifyDamageTaken.new()
			var second := OpModifyDamageTaken.new()
			first.percent = 90
			second.percent = 50
			if explicit_group:
				first.factor_group = "received_damage"
				second.factor_group = "received_damage"
			var power := BattlePowerDefinition.new()
			power.id = "factor_group_case"
			power.display_name = power.id
			power.operations = [first, second]
			if reverse: power.operations.reverse()
			entry.catalog.add_power(power)
			var error := entry.catalog.validation_error()
			if not explicit_group:
				assert_true(power.id in error and "取整" in error, error)
				continue
			assert_eq(error, "")
			var run := F.candidate(entry.initial, entry.catalog)
			run.table.units[ENEMY].base_attack = 20
			var holder: Dictionary = run.table.units[HOLDER]
			holder.energy = 0
			holder.base_defense = 0
			var before: int = holder.hp
			F.mount(run, HOLDER, HOLDER, power)
			F.damage(run, DD_Request.new(ENEMY, HOLDER, 100, 0))
			assert_eq(before - holder.hp, 8, "received_damage 90% and 50% produce 40% in either order")


func test_action_power_before_or_after_is_independent_of_inspector_order() -> void:
	for position: String in ["before", "after"]:
		for reversed in [false, true]:
			var entry := _room()
			var boost := BattlePowerDefinition.new()
			boost.id = "cast_attack"
			boost.display_name = boost.id
			boost.mount_location = "action"
			boost.operations = [F.operation("modify_attack", "power.holder", {"bonus": 40})]
			var skill := F.damage_skill("timed_hit", 1, 100)
			var grant := F.operation("apply_power", "action.actor", {"cast_placement": position}, boost)
			skill.effects.append(grant)
			if reversed: skill.effects.reverse()
			F.equip(entry.catalog, entry.catalog.unit("striker"), skill)
			entry.initial.units[HOLDER].base_attack = 20
			entry.initial.units[ENEMY].energy = 0
			assert_eq(entry.catalog.validation_error(), "")
			var session := BattleSession.new(entry.initial, entry.catalog)
			assert_eq(session.begin().error, "")
			var update := session.submit(BattleIntent.action(session.current_opportunity(), HOLDER, skill.id, ENEMY))
			assert_eq(update.error, "")
			var hits := update.facts.filter(func(f): return f.kind == "hit" and f.recipient == ENEMY)
			assert_eq(hits.map(func(f): return f.base_damage), [60 if position == "before" else 20])
			assert_true(update.state.units[HOLDER].powers.is_empty())


func test_frozen_loss_and_live_hp_after_earlier_response() -> void:
	var entry := _room()
	var run := F.candidate(entry.initial, entry.catalog)
	var holder: Dictionary = run.table.units[HOLDER]
	holder.merge({"energy": 0, "hp": 40, "max_hp": 100, "base_attack": 40, "base_defense": 0, "charge": 0}, true)
	run.table.units[ENEMY].base_attack = 10
	var heal := F.operation("restore_health", "power.holder", {"power_percent": 100})
	var frozen := F.operation("change_energy", "power.holder", {"amount": "event.actual_damage"})
	var below := F.operation("change_charge", "power.holder", {"amount": 5})
	F.mount(run, HOLDER, HOLDER, F.event_power("first_heal", "health_lost", "target", [], [heal]))
	F.mount(run, HOLDER, HOLDER, F.event_power("second_loss", "health_lost", "target", [], [frozen]))
	F.mount(run, HOLDER, HOLDER, F.event_power("third_live", "health_lost", "target", [
		{"left": "power.holder_hp_percent", "compare": "lt", "right": 50}], [below]))
	assert_eq(run.catalog.validation_error(), "")
	F.damage(run, DD_Request.new(ENEMY, HOLDER, 100, 0))
	assert_eq([holder.hp, holder.energy, holder.charge], [70, 10, 10])
	var relevant := run.input_record.facts.filter(func(f):
		return f.kind in ["health_lost", "health_restored", "energy_changed", "damage_finished"])
	assert_eq(relevant.map(func(f): return f.kind), ["health_lost", "health_restored", "energy_changed", "damage_finished"])


func test_deferred_actions_recheck_in_real_enqueue_order() -> void:
	var entry := _room()
	var trigger := F.damage_skill("trigger_once", 1, 100)
	F.equip(entry.catalog, entry.catalog.unit("striker"), trigger)
	for child_id: String in ["early_child", "late_child"]:
		var child := F.damage_skill(child_id, 1, 0)
		var request := F.operation("request_action", "event.selected_target", {}, child)
		var watcher := F.event_power(child_id, "action_finished", "source",
			[{"left": "event.skill", "compare": "eq", "right": trigger.id}], [request])
		F.give_power(entry.catalog, entry.catalog.unit("striker"), watcher)
	assert_eq(entry.catalog.validation_error(), "")
	var session := BattleSession.new(entry.initial, entry.catalog)
	assert_eq(session.begin().error, "")
	var update := session.submit(BattleIntent.action(session.current_opportunity(), HOLDER, trigger.id, ENEMY))
	assert_eq(update.error, "")
	var actions := update.facts.filter(func(f): return f.kind == "action_started")
	assert_eq(actions.map(func(f): return f.skill), ["trigger_once", "early_child", "late_child"])
	var accepted := update.trace.filter(func(r): return r.kind == "request_checked" and r.details.accepted)
	var enqueued := update.trace.filter(func(r): return r.kind == "action_request_enqueued")
	assert_eq(accepted.size(), 2)
	assert_eq(accepted.map(func(r): return r.details.request_id), enqueued.map(func(r): return r.details.request_id))
