extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 2] Verify shared effect traversal and resource visibility from authored operations
## @GenChain: [Real loadouts and authored multi-target effects] -> (execute through skill flow and fact delivery) -> [Ordered writes, snapshots and response counts]
## @GenUnit: Return: Domain facts and limits checked against precomputed outcomes
## @Invariant: Authority: Series, per-recipient writes and operand identity assertions | LegalPath: Exercise the production flow and schema | Never: Mutate shared content resources
## @TestTier: silver
## @TestBasis: 战斗玩法讨论记录.md#行动与技能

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
	run.execution.settle(run, FlowManager_CastSkill.effects_task(run, skill))
	run.end_action()


func _heal_rows(run: BattleCandidate) -> Array:
	return run.input_record.facts.filter(func(f): return f.kind == "health_restored")


func test_group_application_installs_once_on_each_living_ally() -> void:
	var power := load("res://10_Content/Battle/Powers/guard_cover.tres") as BattlePowerDefinition
	var grant := OpApplyPower.new()
	grant.target = "action.selected_target"
	grant.power = power
	grant.distribution = BattleOperationSpec.Distribution.GROUP
	var skill := BattleSkill.new()
	skill.id = "group_cover"
	skill.display_name = skill.id
	skill.target_rule = BattleSkill.Target.ALLY
	skill.effects = [grant]
	var run := _candidate(skill)
	assert_eq(run.catalog.validation_error(), "")
	_use(run, skill, A, B)
	for recipient: String in [A, B]:
		var key := BattlePowerInstance.key(power, recipient, A)
		assert_eq(run.table.units[recipient].powers[key].layers, 1)
	var mounts := run.input_record.facts.filter(func(f):
		return f.kind == "power_changed" and f.after.get("definition") == power.id)
	assert_eq(mounts.map(func(f): return f.target), [B, A])


func test_two_segments_finish_group_in_order_for_skill_and_power() -> void:
	var run := _candidate(HEAL)
	_use(run, HEAL, A, B)
	var hits := _heal_rows(run)
	assert_eq(hits.map(func(f): return f.recipient), [B,A,B,A])
	assert_eq(hits.map(func(f): return f.actual_healing), [10,10,10,10])
	assert_eq(hits.map(func(f): return f.operation_source.segment), [1,1,2,2])
	assert_eq(hits.map(func(f): return f.operation_source.target_index), [1,2,1,2])
	var response_spec := HEAL.effects[0].duplicate() as BattleOperationSpec
	response_spec.target = "power.holder"
	var response := Fixture.on_event("restore_twice", "energy_changed", "target", [],
		response_spec)
	var power := BattlePowerDefinition.new()
	power.id = "respond_with_group_restore"
	power.display_name = power.id
	power.operations = [response]
	run.catalog.add_power(power)
	assert_eq(run.catalog.validation_error(), "")
	Fixture.mount(run, B, A, power)
	Fixture.change_energy(run, C, B, -1)
	var again := _heal_rows(run).slice(4)
	assert_eq(again.map(func(f): return f.recipient), [B,A,B,A])
	assert_eq(again.map(func(f): return f.operation_source.segment), [1,1,2,2])
	assert_eq(again.map(func(f): return f.source), [B,B,B,B])
	assert_eq(again.map(func(f): return f.action_id), ["","","",""])


func test_response_outside_a_skill_binds_fact_amount_and_has_no_skill_selection() -> void:
	var run := _candidate(HEAL)
	var delta := Fixture.operation("change_energy", "power.source", {"amount": "event.actual_energy"})
	var damage := Fixture.operation("deal_damage", "event.source", {"power_percent": 10})
	var watcher := Fixture.event_power("notice_energy", "energy_changed", "target", [], [delta, damage])
	Fixture.mount_separately(run, B, A, watcher)
	assert_eq(run.catalog.validation_error(), "")
	var source_energy: int = run.table.units[A].energy
	Fixture.change_energy(run, C, B, -3)
	assert_eq(run.table.units[A].energy, source_energy - 3)
	var hits := run.input_record.facts.filter(func(f): return f.kind == "hit")
	assert_eq(hits.map(func(f): return [f.source, f.recipient, f.requested_target, f.selected_target]), [[B, C, C, ""]])
	(watcher.operations[0] as OpChangeEnergy).amount_from = "event.recipient"
	assert_ne(run.catalog.validation_error(), "", "An identity cannot supply a signed resource amount")
