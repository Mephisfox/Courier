extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 2] Verify Power response causality, access to bound identities and committed playback
## @GenChain: [Loadable catalog plus local skill and power definitions] -> (run the published fact through production settlement) -> [Causal facts, exact participants and a rollback-safe next choice]
## @GenUnit: Return: Assertions for independent identities, nested fact return, energy playback and termination
## @Invariant: Authority: Response topology acceptance | LegalPath: Use production content admission and the session's normal submit method | Never: Force a response by bypassing the fact producer
## @TestTier: silver
## @TestBasis: BattleRoom 解析器重写方案.md

const Fixture := preload("res://tests/support/battle_test_content.gd")
const ACTOR := "a:striker"
const SOURCE := "a:guard"
const HOLDER := "e:boss"


func test_distinct_caster_power_source_and_holder_on_nested_fact_delivery() -> void:
	var entry := _entry()
	if entry == null:
		return
	var response := Fixture.reaction("pay_three", "energy_changed", "target",
		[{"left": "event.actual_energy", "compare": "eq", "right": 5}],
		[Fixture.operation("change_energy", "action.actor", {"amount": 1}),
			Fixture.operation("change_energy", "power.source", {"amount": 2}),
			Fixture.operation("change_energy", "power.holder", {"amount": 3})])
	var power := _power("three_identities", [response])
	entry.catalog.add_power(power)
	assert_eq(entry.catalog.validation_error(), "")
	var run := Fixture.candidate(entry.initial, entry.catalog)
	for actor in [ACTOR, SOURCE, HOLDER]:
		run.table["units"][actor]["energy"] = 10
	Fixture.mount(run, HOLDER, SOURCE, power)
	run.begin_action({"kind": "shot", "actor": ACTOR, "skill": "fixture", "selected_target": HOLDER})
	Fixture.change_energy(run, ACTOR, HOLDER, 5)
	var energy := run.input_record.facts.filter(func(fact): return fact["kind"] == "energy_changed")
	assert_eq(energy.map(func(fact): return fact["recipient"]), [HOLDER, ACTOR, SOURCE, HOLDER])
	assert_eq(energy.map(func(fact): return fact["energy"]), [15, 11, 12, 18])
	if energy.size() == 4:
		var operations := run.input_record.trace.filter(func(row): return row["kind"] == "operation")
		assert_eq(operations.map(func(row): return row["event_id"]),
			[energy[0]["event_id"], energy[0]["event_id"], energy[0]["event_id"]],
			"Each nested fact returns to the originating response")
		assert_eq(energy[1]["parent_cause_id"], energy[2]["parent_cause_id"])
		assert_ne(energy[1]["event_id"], energy[2]["event_id"])
		_assert_observer_window_fact_link(run, energy[1])
	assert_eq(run.current_event_id(), "")


func test_nested_energy_loop_rejects_candidate_then_accepts_another_skill() -> void:
	var entry := _entry()
	if entry == null:
		return
	var pulse := BattleSkill.new()
	pulse.id = "raise_one"
	pulse.display_name = "回精一点"
	pulse.target_rule = BattleSkill.Target.SELF
	pulse.effects = [Fixture.operation("change_energy", "action.actor", {"amount": 1})]
	var striker := entry.catalog.unit("striker")
	Fixture.equip(entry.catalog, striker, pulse)
	var loop_conditions: Array[Dictionary] = [{"left": "event.actual_energy", "compare": "gt", "right": 0}]
	var lose := Fixture.reaction("pay_back", "energy_changed", "target", loop_conditions,
		[Fixture.operation("change_energy", "power.holder", {"amount": -1})])
	var refund := Fixture.reaction("refund", "energy_changed", "target",
		[{"left": "event.actual_energy", "compare": "lt", "right": 0}],
		[Fixture.operation("change_energy", "power.holder", {"amount": 1})])
	Fixture.give_power(entry.catalog, striker, _power("loop", [lose, refund]))
	var alternative := Fixture.damage_skill("safe_attack", 1, 10)
	alternative.skill_type = "skill_2"
	Fixture.equip(entry.catalog, striker, alternative)
	var built := BattleBuildInitialState.build(entry.party, "response_rewrite", entry.catalog)
	assert_eq(built["error"], "")
	if not str(built["error"]).is_empty():
		return
	var state: Dictionary = built["state"]
	state["units"][ACTOR]["energy"] = 4
	var session := BattleSession.new(state, entry.catalog)
	var opened := session.begin()
	assert_eq(opened.error, "")
	if not opened.error.is_empty():
		return
	var before := session.checkpoint()
	var failed := session.submit(BattleIntent.action(session.current_opportunity(), ACTOR, pulse.id, ACTOR))
	assert_eq(failed.status, "rolled_back")
	assert_true(failed.facts.is_empty() and failed.window == null)
	assert_eq(session.checkpoint(), before)
	var diagnostics := failed.trace.filter(func(row): return row["kind"] == "resolution_limit")
	assert_eq(diagnostics.size(), 1)
	if diagnostics.size() == 1:
		var chain: Array = diagnostics[0]["details"]["cause_chain"]
		var reactions := chain.filter(func(item): return item["kind"] == "response")
		assert_true(reactions.size() > 2)
		assert_true(reactions.any(func(item): return item["reaction_id"] == "pay_back"))
		assert_true(reactions.any(func(item): return item["reaction_id"] == "refund"))
		assert_true(reactions.all(func(item): return not str(item["power_instance_id"]).is_empty()))
		for index in range(1, chain.size()):
			assert_eq(chain[index]["parent_id"], chain[index - 1]["id"])
	var safe := session.submit(BattleIntent.action(session.current_opportunity(), ACTOR, alternative.id, HOLDER))
	assert_eq(safe.error, "")
	assert_ne(safe.attempt_id, failed.attempt_id)


func test_playback_reveals_each_energy_write_including_its_nested_response() -> void:
	var entry := _entry()
	if entry == null:
		return
	var reward := Fixture.reaction("give_partner_one", "energy_changed", "target",
		[{"left": "event.actual_energy", "compare": "gt", "right": 0}],
		[Fixture.operation("change_energy", "power.source", {"amount": 1})])
	var power := _power("recovery_bonus", [reward])
	entry.catalog.add_power(power)
	assert_eq(entry.catalog.validation_error(), "")
	var run := Fixture.candidate(entry.initial, entry.catalog)
	run.table.units[ACTOR].energy = 2
	run.table.units[SOURCE].energy = 8
	var before := run.table.duplicate(true)
	Fixture.mount(run, ACTOR, SOURCE, power)
	run.begin_action({"kind": "shot", "actor": ACTOR, "selected_target": SOURCE, "skill": "test_recover"})
	var root_action := run.current_action_id()
	Fixture.change_energy(run, ACTOR, ACTOR, 3)
	Fixture.change_energy(run, ACTOR, SOURCE, -3)
	run.end_action()
	assert_eq(run.failure, "")
	assert_eq(run.table.units[SOURCE].energy, 6)
	var facts := run.input_record.facts.filter(func(fact): return fact.kind == "energy_changed")
	assert_eq(facts.map(func(fact): return [fact.recipient, fact.energy]), [[ACTOR, 5], [SOURCE, 9], [SOURCE, 6]])
	if facts.size() != 3:
		return
	assert_eq([facts[0].parent_cause_id, facts[2].parent_cause_id], [root_action, root_action])
	assert_eq(facts[1].operation_source.trigger_fact_sequence, facts[0].fact_sequence)
	var playback := BattlePlayback.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(playback)
	var shown: Array = []
	playback.fact_revealed.connect(func(fact: Dictionary, _caption: String):
		if fact.kind == "energy_changed":
			shown.append([playback.frame.units[ACTOR].energy, playback.frame.units[SOURCE].energy]))
	playback.start(before, run.table, run.input_record.facts, "energy_playback")
	playback._process(10.0)
	assert_eq(shown, [[5, 8], [5, 9], [5, 6]], "Check every actual presentation frame before the final checkpoint replaces it")
	playback.free()
	_assert_observer_window_fact_link(run, facts[0])


func _entry() -> BattleEntry:
	var defaults := load("res://10_Content/NewGame/defaults.tres") as NewGameDefaults
	var party := defaults.party.map(func(character: CharacterDefinition): return character.resource_path)
	var input := BattlePrepareRoom.prepare("response_rewrite", "res://10_Content/Battle/Encounters/regular.tres", {"party": party})
	assert_eq(input["error"], "")
	return input.get("entry")


func _assert_observer_window_fact_link(run: BattleCandidate, produced: Dictionary) -> void:
	var update := BattleUpdate.new()
	update.attempt_id = run.attempt_id
	update.state = run.table
	update.facts = run.input_record.facts
	update.trace = run.input_record.trace
	var observer_window := (load("res://30_BattleRoom/View/ObserverWindow/ObserverWindow.tscn") as PackedScene).instantiate() as ObserverWindow
	(Engine.get_main_loop() as SceneTree).root.add_child(observer_window)
	observer_window.add_update({}, {"attempt_id": update.attempt_id, "state": update.state, "facts": update.facts, "trace": update.trace})
	var traces := run.input_record.trace.filter(func(row): return row["kind"] == "event" and row["event_id"] == produced["event_id"])
	assert_eq(traces.size(), 1)
	if traces.size() == 1:
		assert_eq(observer_window.timeline_records.source_fact(traces[0]), produced, "The displayed source is the exact committed fact")
		var details := observer_window.timeline_records.record_detail(traces[0])
		assert_true("已发布事实" in details and produced["event_id"] in details)
		assert_true(produced["parent_cause_id"] in details and produced["recipient"] in details)
	var responses := run.input_record.trace.filter(func(row): return row.kind == "reaction_conditions" and row.event_id == produced.event_id)
	for response in responses:
		assert_eq(observer_window.timeline_records.source_fact(response), produced, "A response points back to its own published fact")
	observer_window.free()


func _power(id: String, reactions: Array[BattleEventReaction]) -> BattlePowerDefinition:
	var power := BattlePowerDefinition.new()
	power.id = id
	power.display_name = id
	power.reactions = reactions
	return power
