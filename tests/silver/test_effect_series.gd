extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 2] Verify shared effect traversal and resource visibility from authored operations
## @GenChain: [Real loadouts and authored multi-target effects] -> (execute through skill flow and fact delivery) -> [Ordered writes, snapshots and response counts]
## @GenUnit: Return: Domain facts and limits checked against precomputed outcomes
## @Invariant: Authority: Series, per-recipient writes and operand identity assertions | LegalPath: Exercise the production flow and schema | Never: Mutate shared content resources
## @TestTier: silver
## @TestBasis: BattleRoom 解析器重写方案.md

const Fixture := preload("res://tests/support/battle_test_content.gd")
const HEAL := preload("res://10_Content/Battle/Skills/group_restore.tres")
const A := "a:striker"
const B := "a:guard"
const C := "e:boss"


func _candidate(skill: BattleSkill) -> BattleCandidate:
	var defaults := load("res://10_Content/NewGame/defaults.tres") as NewGameDefaults
	var paths := defaults.party.map(func(character: CharacterDefinition): return character.resource_path)
	var prepared := BattlePrepareRoom.prepare("effect_series", "res://10_Content/Battle/Encounters/regular.tres", {"party": paths})
	assert_eq(prepared.error, "")
	var entry: BattleEntry = prepared.entry
	entry.catalog.add_skill(skill)
	var run := Fixture.candidate(entry.initial, entry.catalog)
	BattleRoundState.begin_round(run.table)
	for member: String in run.table["allies"]:
		run.table.units[member].hp = 10 if member in [A, B] else 0
		run.table.units[member].base_attack = 40
	return run


func _use(run: BattleCandidate, skill: BattleSkill, actor: String, target: String) -> void:
	run.begin_action({"kind": "shot", "actor": actor, "skill": skill.id, "selected_target": target})
	FlowManager_CastSkill.effects(run, skill)
	run.end_action()


func _heal_rows(run: BattleCandidate) -> Array:
	return run.input_record.facts.filter(func(f): return f.kind == "health_restored")


func test_two_segments_finish_group_in_order_for_skill_and_power() -> void:
	var run := _candidate(HEAL)
	assert_eq(HEAL.tooltip(), "两段群疗 · 100 充能")
	_use(run, HEAL, A, B)
	var hits := _heal_rows(run)
	assert_eq(hits.map(func(f): return f.recipient), [B,A,B,A])
	assert_eq(hits.map(func(f): return f.actual_healing), [10,10,10,10])
	assert_eq(hits.map(func(f): return f.operation_source.segment), [1,1,2,2])
	assert_eq(hits.map(func(f): return f.operation_source.target_index), [1,2,1,2])
	var response_spec := HEAL.effects[0].duplicate() as BattleOperationSpec
	response_spec.target = "power.holder"
	var response := Fixture.reaction("restore_twice", "energy_changed", "target", [], [response_spec])
	var power := BattlePowerDefinition.new()
	power.id = "respond_with_group_restore"
	power.display_name = power.id
	power.reactions = [response]
	run.catalog.add_power(power)
	assert_eq(run.catalog.validation_error(), "")
	Fixture.mount(run, B, A, power)
	Fixture.change_energy(run, C, B, -1)
	var again := _heal_rows(run).slice(4)
	assert_eq(again.map(func(f): return f.recipient), [B,A,B,A])
	assert_eq(again.map(func(f): return f.operation_source.segment), [1,1,2,2])
	assert_eq(again.map(func(f): return f.source), [B,B,B,B])
	assert_eq(again.map(func(f): return f.action_id), ["","","",""])


func test_source_holder_and_actor_bind_independently() -> void:
	var run := _candidate(HEAL)
	for member: String in [A,B,C]:
		run.table.units[member].energy = 5
	var mount := BattlePowerDefinition.new()
	mount.id = "three_roles"
	mount.display_name = mount.id
	mount.reactions = [Fixture.reaction("on_heal", "health_restored", "target", [], [
		Fixture.operation("change_energy", "action.actor", {"amount": 1}),
		Fixture.operation("change_energy", "power.holder", {"amount": 2}),
		Fixture.operation("change_energy", "power.source", {"amount": 3})])]
	run.catalog.add_power(mount)
	assert_eq(run.catalog.validation_error(), "")
	Fixture.mount(run, B, C, mount)
	run.begin_action({"kind":"shot","actor":A,"skill":HEAL.id,"selected_target":B})
	Fixture.heal(run, A, B, 10)
	assert_eq([run.table.units[A].energy, run.table.units[B].energy, run.table.units[C].energy], [6,7,8])


func test_healing_formula_opening_and_invalid_operation_shapes() -> void:
	var run := _candidate(HEAL)
	var boost := BattlePowerDefinition.new()
	boost.id = "increased_healing"
	boost.display_name = boost.id
	boost.values = {Hook_HealingReceived.RECEIVED_PERCENT: 150}
	run.catalog.add_power(boost)
	assert_eq(run.catalog.validation_error(), "")
	Fixture.mount(run, B, B, boost)
	_use(run, HEAL, A, B)
	assert_eq(_heal_rows(run).map(func(f): return f.actual_healing), [15, 10, 15, 10])
	boost.use_scope = "damage"
	boost.uses = 1
	assert_ne(run.catalog.validation_error(), "", "Healing's ongoing multiplier has no per-damage consumption")

	var invalid := HEAL.effects[0].duplicate() as BattleOperationSpec
	invalid.arguments["hit_count"] = 2
	assert_false(Validate_SkillEffect.accepts(invalid))
	invalid.arguments.erase("hit_count")
	invalid.bounce_count = 1
	assert_false(Validate_SkillEffect.accepts(invalid), "Bounce count requires bounce distribution")


func test_response_outside_a_skill_binds_fact_amount_and_has_no_skill_selection() -> void:
	var run := _candidate(HEAL)
	var delta := Fixture.operation("change_energy", "power.source", {"amount": "event.actual_energy"})
	var damage := Fixture.operation("deal_damage", "event.source", {"power_percent": 10})
	var watcher := BattlePowerDefinition.new()
	watcher.id = "energy_watcher"
	watcher.display_name = watcher.id
	watcher.reactions = [Fixture.reaction("notice_energy", "energy_changed", "target", [], [delta, damage])]
	run.catalog.add_power(watcher)
	assert_eq(run.catalog.validation_error(), "")
	Fixture.mount(run, B, A, watcher)
	var source_energy: int = run.table.units[A].energy
	Fixture.change_energy(run, C, B, -3)
	assert_eq(run.table.units[A].energy, source_energy - 3)
	var hits := run.input_record.facts.filter(func(f): return f.kind == "hit")
	assert_eq(hits.map(func(f): return [f.source, f.recipient, f.requested_target, f.selected_target]), [[B, C, C, ""]])
	delta.arguments["amount"] = "event.recipient"
	assert_ne(run.catalog.validation_error(), "", "An identity cannot supply a signed resource amount")
