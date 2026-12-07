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
	var definition := entry.catalog.unit(unit)
	var skill := Fixture.damage_skill(unit + "_counted_skill", 1, 1)
	skill.skill_type = "ultimate"
	skill.power_cost = definition.inserted_turn_power
	entry.catalog.add_skill(skill)
	definition.insertion_mode = "counter"
	definition.max_charge = 0
	definition.counter_type = condition
	definition.counter_count = count
	definition.counter_skill = skill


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


func test_counter_resets_at_entry_and_failed_prepare_finishes_until_a_new_zero() -> void:
	var entry := _entry()
	var boss := entry.catalog.unit("boss")
	boss.counter_type = "own_health_lost"
	boss.counter_count = 1
	var follow := Fixture.damage_skill("counter_follow", 1, 1)
	var fixed := Fixture.damage_skill("paid_counter", 1, 1)
	fixed.energy_cost = 5
	fixed.effects.append(Fixture.operation("request_action", "action.selected_target", {}, follow))
	boss.counter_skill = fixed
	entry.catalog.add_skill(fixed)
	var drain := Fixture.event_power("first_prepare_drain", "turn_started", "target", [],
		[Fixture.operation("change_energy", "power.holder", {"amount": -40})])
	drain.operations[0].spend_when = "triggered"
	drain.operations[0].spend_layers = 1
	Fixture.give_power(entry.catalog, boss, drain)
	var restore := BattleSkill.new()
	restore.id = "restore_boss_energy"
	restore.display_name = restore.id
	restore.effects = [Fixture.operation("change_energy", "action.selected_target", {"amount": 20})]
	Fixture.equip(entry.catalog, entry.catalog.unit("medic"), restore)
	assert_eq(entry.catalog.validation_error(), "")

	entry.initial.units["a:guard"].charge = entry.initial.units["a:guard"].max_charge
	var session := BattleSession.new(entry.initial, entry.catalog)
	var opened := session.begin()
	var hit := session.submit(BattleIntent.action(opened.window, ACTOR, "breaker_single", TARGET))
	assert_eq(hit.error, "")
	var ready: Dictionary = hit.state.units[TARGET].ultimate_counter.ready_source
	assert_eq(ready.get("kind"), "health_lost")
	var queued := session.submit(BattleIntent.insertion(hit.window, "a:guard"))
	assert_eq(queued.error, "")
	var failed := session.complete_playback(hit.window.playback_id)
	assert_eq(failed.error, "")
	assert_eq(failed.state.units[TARGET].energy, 0)
	assert_eq(failed.state.units[TARGET].ultimate_counter.remaining, 1)
	assert_true(failed.state.units[TARGET].ultimate_counter.ready_source.is_empty())
	var marker := Fixture.starting_power(failed.state.units[TARGET], "inserted_turn")
	assert_eq([marker.get("layers"), marker.get("remaining_duration")], [1, 2])
	assert_false(failed.facts.any(func(f): return f.kind == "action_started"))
	var empty_turn := failed.facts.filter(func(f): return (f.kind == "ultimate_counter_changed" and f.target == TARGET) \
		or (f.kind == "power_changed" and f.target == TARGET and f.after.get("definition") == "inserted_turn") \
		or (f.kind in ["turn_started", "turn_finished"] and f.actor == TARGET))
	assert_eq(empty_turn.map(func(f): return f.kind), ["ultimate_counter_changed", "power_changed", "turn_started", "turn_finished"])
	if empty_turn.size() == 4:
		assert_eq(empty_turn[0].source_fact, ready)
		assert_eq(empty_turn[2].turn_id, empty_turn[3].turn_id)
		assert_eq(empty_turn[2].turn_kind, "inserted")

	assert_eq([failed.window.turn_kind, failed.window.actors], ["inserted", ["a:guard"]])
	assert_eq(failed.state.insert_turns.size(), 1)
	var defended := session.submit(BattleIntent.action(failed.window, "a:guard", "guard", "a:guard"))
	assert_eq(defended.error, "")
	var resumed := session.complete_playback(defended.window.playback_id)
	assert_eq(resumed.window.turn_ids["a:medic"], opened.window.turn_ids["a:medic"])
	var restored := session.submit(BattleIntent.action(resumed.window, "a:medic", restore.id, TARGET))
	assert_eq(restored.error, "")
	assert_true(restored.state.insertion_requests.is_empty())
	var next := session.complete_playback(restored.window.playback_id)
	assert_false(next.facts.any(func(f): return f.kind == "turn_started" and f.actor == TARGET))
	var ordinary: Dictionary = next.player_options["a:guard"].skill_1
	var new_hit := session.submit(BattleIntent.action(next.window, "a:guard", ordinary.skill_id, TARGET))
	assert_eq(new_hit.error, "")
	var new_source: Dictionary = new_hit.state.units[TARGET].ultimate_counter.ready_source
	assert_eq(new_source.get("kind"), "health_lost")
	assert_ne(new_source, ready)
	var success := session.complete_playback(new_hit.window.playback_id)
	assert_eq(success.error, "")
	var results := success.facts.filter(func(f): return f.kind in ["action_finished", "ultimate_counter_changed"])
	assert_eq(results.map(func(f): return f.kind), ["ultimate_counter_changed", "action_finished", "action_finished"])
	if results.size() != 3:
		return
	assert_eq([results[1].skill, results[2].skill], [fixed.id, follow.id])
	assert_eq(results[0].source_fact, new_source)
	assert_false(str(results[0].request_id).is_empty())
	assert_eq(success.state.units[TARGET].ultimate_counter.remaining, 1)
	assert_true(success.state.units[TARGET].ultimate_counter.ready_source.is_empty())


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


func test_counter_turn_refuses_an_equipped_substitute_for_its_fixed_skill() -> void:
	var entry := _entry()
	var run := Fixture.candidate(entry.initial, entry.catalog)
	var boss := entry.catalog.unit("boss")
	Fixture.mount(run, TARGET, TARGET, boss.counter_skill.power_cost)
	BattleTurnState.start_inserted(run.table, TARGET)
	var turn := BattleTurnState.active(run.table)
	turn.status = BattleTurnState.OPEN
	turn.request_id = "counted_turn"
	turn.counter_source = {"fact_sequence": 4}
	var request := {"kind": "insertion", "actor": TARGET, "selected_target": ACTOR,
		"request_id": turn.request_id, "counter_source": turn.counter_source, "skill": boss.counter_skill.id}
	var validator := SkillActionValidator.new(entry.catalog)
	run.begin_action(request)
	assert_eq(validator.check_start(run.table, run.action).error, "")
	run.end_action()
	request.skill = boss.equipped_skill("skill_1").id
	run.begin_action(request)
	assert_eq(validator.check_start(run.table, run.action).error, "wrong_counter_skill")
	run.end_action()


func test_counter_preflight_leaves_rng_untouched_for_missing_marker_or_absent_target() -> void:
	for reason: String in ["missing_power_cost", "target_ineligible"]:
		var entry := _entry()
		var boss := entry.catalog.unit("boss")
		boss.counter_type = "own_health_lost"
		boss.counter_count = 1
		entry.initial.units[TARGET].ultimate_counter.remaining = boss.counter_count
		var price := boss.counter_skill.power_cost
		assert_eq(price, boss.inserted_turn_power)
		if reason == "missing_power_cost":
			boss.inserted_turn_power = null
		else:
			var fixed := boss.counter_skill.duplicate() as BattleSkill
			fixed.id = "solo_boss_needs_ally"
			fixed.target_rule = BattleSkill.Target.OTHER_ALLY
			boss.counter_skill = fixed
			entry.catalog.add_skill(fixed)
			entry.initial.units["e:left"].hp = 0
			entry.initial.units["e:right"].hp = 0
		assert_eq(entry.catalog.validation_error(), "")
		var session := BattleSession.new(entry.initial, entry.catalog)
		var opened := session.begin()
		var hit := session.submit(BattleIntent.action(opened.window, ACTOR, "breaker_single", TARGET))
		assert_eq(hit.error, "")
		assert_eq(hit.state.units[TARGET].ultimate_counter.remaining, 0)
		var finished := session.complete_playback(hit.window.playback_id)
		assert_eq(finished.error, "")
		assert_eq(finished.state.rng, hit.state.rng)
		assert_eq(finished.state.units[TARGET].ultimate_counter.remaining, 1)
		assert_eq(finished.state.units[TARGET].energy, hit.state.units[TARGET].energy)
		assert_true(finished.state.insert_turns.is_empty())
		assert_false(finished.facts.any(func(f): return f.kind == "action_started" or f.get("reason") == "skill_cost"))
		var closed := finished.facts.filter(func(f): return f.kind == "turn_finished" and f.actor == TARGET)
		assert_eq(closed.size(), 1)
		var marker := Fixture.starting_power(finished.state.units[TARGET], price.id)
		assert_eq(marker.is_empty(), reason == "missing_power_cost")
		var skipped := finished.trace.filter(func(row): return row.kind == "insertion_no_action")
		assert_eq(skipped.map(func(row): return row.details.get("reason")), [reason])
