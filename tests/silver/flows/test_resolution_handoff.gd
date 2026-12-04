extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 2] Verify cross-boundary count, requested-turn and cross-holder response deliveries
## @GenChain: [Session input and configured skills or Powers] -> (settle one root and resume progression) -> [Published facts, window and candidate state]
## @GenUnit: Return: Exact opportunity and first-zero provenance assertions
## @Invariant: Authority: Expected public combat outcomes | LegalPath: Use Session casting and playback completion | Never: Schedule a requested turn in a fixture
## @TestTier: silver
## @TestBasis: 30_BattleRoom/20_Combat/Resolution/README.md#从一招找到本击的顺序

const Fixture := preload("res://tests/support/battle_test_content.gd")
const DEFAULTS := preload("res://10_Content/NewGame/defaults.tres")
const ACTOR := "a:breaker"
const TARGET := "e:boss"


func _entry() -> BattleEntry:
	var party := DEFAULTS.party.map(func(member: CharacterDefinition): return member.resource_path)
	var prepared := BattlePrepareRoom.prepare("resolution_handoff", "res://10_Content/Battle/Encounters/regular.tres", {"party": party})
	assert_eq(prepared.error, "")
	return prepared.entry


func _equip_counter(entry: BattleEntry, unit: String, condition: String, count: int) -> void:
	var skill := Fixture.damage_skill(unit + "_counted_skill", 1, 1)
	skill.skill_type = "ultimate"
	skill.counter_type = condition
	skill.counter_count = count
	Fixture.equip(entry.catalog, entry.catalog.unit(unit), skill)


func test_each_actual_loss_counts_until_first_zero_in_one_action() -> void:
	var entry := _entry()
	var hit := Fixture.damage_skill("three_counted_hits", 3, 100)
	Fixture.equip(entry.catalog, entry.catalog.unit("breaker"), hit)
	_equip_counter(entry, "boss", "own_health_lost", 2)
	entry.initial.units[TARGET].merge({"hp": 2000, "max_hp": 2000, "base_defense": 0}, true)
	var session := BattleSession.new(entry.initial, entry.catalog)
	var opened := session.begin()
	assert_eq(opened.error, "")
	if opened.window == null:
		return
	var cast := session.submit(BattleIntent.action(opened.window, ACTOR, hit.id, TARGET))
	assert_eq(cast.error, "")
	if cast.window == null:
		return
	var losses := cast.facts.filter(func(fact): return fact.kind == "health_lost" and fact.recipient == TARGET)
	var changes := cast.facts.filter(func(fact): return fact.kind == "ultimate_counter_changed" and fact.target == TARGET)
	assert_eq(losses.size(), 3)
	assert_eq(changes.size(), 2)
	if losses.size() == 3 and changes.size() == 2:
		assert_eq(changes.map(func(fact): return fact.remaining), [1, 0])
		assert_eq(changes[0].source_fact.fact_sequence, losses[0].fact_sequence)
		assert_eq(cast.state.units[TARGET].ultimate_counter.ready_source.fact_sequence, losses[1].fact_sequence)


func test_requested_turn_is_admitted_after_regular_turn_closes_and_counts() -> void:
	var entry := _entry()
	_equip_counter(entry, "breaker", "own_regular_turn_finished", 2)
	var extra := OpRequestTurn.new()
	extra.timing = "turn_ended"
	extra.scope = "target"
	extra.target = "power.holder"
	extra.once_per = "round"
	var power := BattlePowerDefinition.new()
	power.id = "one_extra_turn"
	power.display_name = power.id
	power.operations = [extra]
	Fixture.give_power(entry.catalog, entry.catalog.unit("breaker"), power)
	assert_eq(entry.catalog.validation_error(), "")
	var session := BattleSession.new(entry.initial, entry.catalog)
	var opened := session.begin()
	assert_eq(opened.error, "")
	if opened.window == null:
		return
	var original: String = opened.window.turn_ids[ACTOR]
	var cast := session.submit(BattleIntent.action(opened.window, ACTOR, "breaker_hit", TARGET))
	assert_eq(cast.error, "")
	if cast.window == null:
		return
	var after := session.complete_playback(cast.window.playback_id)
	assert_eq(after.error, "")
	if after.window == null:
		return
	var issued := after.trace.filter(func(row): return row.kind == "turn_request_enqueued")
	var grants := after.trace.filter(func(row): return row.kind == "turn_scheduled")
	var closed := after.facts.filter(func(fact): return fact.kind == "turn_finished" and fact.turn_id == original)
	assert_eq(issued.size(), 1)
	assert_eq(grants.size(), 1)
	assert_eq(closed.size(), 1)
	assert_eq(after.state.units[ACTOR].ultimate_counter.remaining, 1)
	assert_true(ACTOR in after.window.actors)
	if issued.size() == 1 and grants.size() == 1 and ACTOR in after.window.actors:
		assert_eq(issued[0].details.request_id, grants[0].details.request_id)
		assert_eq(grants[0].details.granted_turn_id, after.window.turn_ids[ACTOR])
		assert_ne(original, after.window.turn_ids[ACTOR])
		assert_eq(after.window.to_dictionary(), session.current_opportunity().to_dictionary())
		after.window.actors.clear()
		assert_true(ACTOR in session.current_opportunity().actors, "External readers cannot edit the published stop")


func test_cross_holder_refresh_cannot_replace_a_participant_of_the_already_open_loss() -> void:
	var entry := _entry()
	var run := Fixture.candidate(entry.initial, entry.catalog)
	run.table.units[ACTOR].merge({"hp": 100, "max_hp": 100, "base_defense": 0, "charge": 0}, true)
	run.table.units[TARGET].base_attack = 12
	var recipient_op := Fixture.operation("change_charge", "power.holder", {"amount": 6})
	var recipient_power := Fixture.event_power("pending_recipient", "health_lost", "target", [], [recipient_op])
	var refresh := Fixture.operation("apply_power", "event.recipient", {}, recipient_power)
	var once := Fixture.event_power("earlier_enemy_refresh", "health_lost", "field", [], [refresh])
	once.operations[0].spend_when = "triggered"
	once.operations[0].spend_layers = 1
	# The earlier enemy mount is encountered after the ally when scanning formation seats.
	Fixture.mount(run, TARGET, TARGET, once)
	var original := Fixture.mount(run, ACTOR, ACTOR, recipient_power)
	var key: String = original.key
	assert_eq(entry.catalog.validation_error(), "")
	Fixture.damage(run, DD_Request.for_turn(TARGET, ACTOR, 100))
	assert_eq(run.failure, "")
	assert_ne(original.after.instance_id, run.table.units[ACTOR].powers[key].instance_id)
	assert_eq(run.table.units[ACTOR].charge, 0, "The refreshed instance has no slot in the open loss")
	Fixture.damage(run, DD_Request.for_turn(TARGET, ACTOR, 100))
	assert_eq(run.failure, "")
	assert_eq(run.table.units[ACTOR].charge, 6, "The replacement instance participates in the next loss")
