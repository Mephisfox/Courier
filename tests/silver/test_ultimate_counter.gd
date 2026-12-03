extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 1] Verify ordered counter readiness and insertion through production Session windows
## @GenChain: [Local loadouts and controlled combat positions] -> (settle facts, reopen windows and complete playback) -> [Eligibility, FIFO and target evidence]
## @GenUnit: Return: Ordered counter changes, reservations, casts and restored turns
## @Invariant: Authority: Counter regression expectations | LegalPath: Seed before Session creation and drive public inputs | Never: Alter a committed combat table
## @TestTier: silver
## @TestBasis: 统一大招与独立计数器短方案.md

const Fixture := preload("res://tests/support/battle_test_content.gd")
const REGULAR := "res://10_Content/Battle/Encounters/regular.tres"
const BOSS := "e:boss"
const MEDIC := "a:medic"
const STRIKER := "a:striker"


func _entry(encounter := REGULAR) -> BattleEntry:
	var defaults := load("res://10_Content/NewGame/defaults.tres") as NewGameDefaults
	var party := defaults.party.map(func(character): return character.resource_path)
	var prepared := BattlePrepareRoom.prepare("counter_contract", encounter, {"party": party})
	assert_eq(prepared.error, "")
	return prepared.entry


func _equip(entry: BattleEntry, actor: String, target := BattleSkill.Target.OPPONENT) -> BattleSkill:
	var skill := Fixture.damage_skill("counter_" + actor.get_slice(":", 1), 1, 1)
	skill.skill_type = "ultimate"
	skill.counter_type = "own_health_lost"
	skill.counter_count = 1
	skill.target_rule = target

	Fixture.equip(entry.catalog, entry.catalog.unit(entry.initial.units[actor].definition), skill)
	UltimateCounter.configure(entry.initial.units[actor], skill)
	return skill


func _ready_at_checkpoint(entry: BattleEntry, actor: String, source: Dictionary) -> void:
	var counter: Dictionary = entry.initial.units[actor].ultimate_counter
	counter.remaining = 0
	counter.ready_source = source


func _rows(update: BattleUpdate, kind: String) -> Array:
	return update.trace.filter(func(r): return r.kind == kind)


func _actions(update: BattleUpdate) -> Array:
	return update.facts.filter(func(f): return f.kind == "action_started")


func test_observation_counts_only_matching_owners_regular_turns_or_positive_shares() -> void:
	var entry := _entry()
	var skill := _equip(entry, MEDIC)
	skill.counter_count = 2
	var run := Fixture.candidate(entry.initial, entry.catalog)
	var counter: Dictionary = run.table.units[MEDIC].ultimate_counter
	counter.remaining = 2
	var turns: Dictionary = run.table.units[BOSS].ultimate_counter
	BattleTurnState.schedule_regular(run.table, BOSS)
	BattleTurnState.activate_actor(run.table, BOSS)
	run.add_fact({"kind": "turn_finished", "actor": BOSS})
	assert_eq(turns.remaining, 2)
	BattleTurnState.start_inserted(run.table, BOSS)
	run.add_fact({"kind": "turn_finished", "actor": BOSS})
	assert_eq(turns.remaining, 2)
	run.table.insert_turns.pop_back()
	BattleTurnState.schedule_regular(run.table, BOSS)
	run.add_fact({"kind": "turn_finished", "actor": BOSS})
	assert_eq(turns.remaining, 1, "An additional regular Turn counts")
	for victim in [STRIKER, BOSS]:
		run.add_fact({"kind": "health_lost", "recipient": victim, "actual_damage": 3})
	run.add_fact({"kind": "health_lost", "recipient": MEDIC, "actual_damage": 0})
	assert_eq(counter.remaining, 2)
	for share in ["first", "second", "third"]:
		run.add_fact({"kind": "health_lost", "recipient": MEDIC, "actual_damage": 2, "share_id": share})
	var source: Dictionary = counter.ready_source
	assert_eq(run.input_record.facts[source.fact_sequence - 1].share_id, "second")
	assert_eq(counter.remaining, 0)
	assert_eq(turns.remaining, 1, "Another condition cannot decrement a Turn counter")
	var standalone := InputRecord.new()
	assert_eq(standalone.append_fact({}, {"kind": "health_lost"}, "").fact_sequence, 1)
	assert_eq(standalone.facts.size(), 1, "A fact recorder works without a subscriber")


func test_same_source_tie_uses_registration_order_and_preserves_parent_fifo() -> void:
	var entry := _entry()
	var order := [MEDIC, STRIKER]
	var source := {"step": 0, "fact_sequence": 9, "attempt_id": "prior", "kind": "health_lost", "actor": MEDIC}
	for actor: String in order:
		_equip(entry, actor)
		_ready_at_checkpoint(entry, actor, source)
	# Restore two ready holders at the same boundary. One unit-scoped fact normally has only one owner.
	var session := BattleSession.new(entry.initial, entry.catalog)
	var first := session.begin()
	assert_eq(first.error, "")
	assert_eq(_actions(first).map(func(f): return f.source), [MEDIC])
	assert_eq(first.state.insertion_requests.map(func(r): return r.actor), [STRIKER])
	var second := session.complete_playback(first.window.playback_id)
	assert_eq(_actions(second).map(func(f): return f.source), [STRIKER])
	var returned := session.complete_playback(second.window.playback_id)
	assert_eq(_rows(returned, "ultimate_resumed").map(func(r): return r.details.inserted_turn_id),
		[second.window.turn_id, first.window.turn_id])
	assert_eq(returned.state.insert_turns, [])
	for actor: String in order:
		assert_eq(returned.state.units[actor].ultimate_counter.remaining, 1)


func test_one_group_attack_queues_two_holders_in_first_ready_fact_order() -> void:
	var entry := _entry()
	for actor in [BOSS, "e:left"]:
		_equip(entry, actor)
	var sweep := Fixture.damage_skill("counted_group", 2, 6)
	sweep.effects[0].distribution = BattleOperationSpec.Distribution.GROUP
	Fixture.equip(entry.catalog, entry.catalog.unit("striker"), sweep)
	var session := BattleSession.new(entry.initial, entry.catalog)
	var opened := session.begin()
	var hit := session.submit(BattleIntent.action(opened.window, STRIKER, sweep.id, BOSS))
	assert_eq(hit.error, "")
	assert_eq(_actions(hit).size(), 1)
	var bookings: Array = hit.state.insertion_requests
	assert_eq(bookings.map(func(r): return r.actor), [BOSS, "e:left"], "First hit on primary precedes the left seat")
	if bookings.size() != 2: return
	assert_true(bookings[0].counter_source.fact_sequence < bookings[1].counter_source.fact_sequence)
	var first := session.complete_playback(hit.window.playback_id)
	var second := session.complete_playback(first.window.playback_id)
	var resumed := session.complete_playback(second.window.playback_id)
	assert_eq(_actions(first).map(func(f): return f.request_id), [bookings[0].request_id])
	assert_eq(_actions(second).map(func(f): return f.request_id), [bookings[1].request_id])
	assert_eq(_rows(resumed, "ultimate_resumed")[0].details.resume_turn_id, hit.window.turn_id)


func test_no_legal_target_holds_one_shot_until_replacement_and_blocks_external_routes() -> void:
	var entry := _entry()
	var skill := _equip(entry, MEDIC, BattleSkill.Target.OTHER_ALLY)
	for actor: String in entry.initial.allies:
		if actor != MEDIC:
			entry.initial.units[actor].hp = 0
	var source := {"step": 0, "fact_sequence": 1, "attempt_id": "prior", "kind": "health_lost", "actor": MEDIC}
	_ready_at_checkpoint(entry, MEDIC, source)
	var session := BattleSession.new(entry.initial, entry.catalog)
	var opened := session.begin()
	assert_eq(opened.state.units[MEDIC].ultimate_counter.ready_source, source)
	assert_eq(opened.state.rng, entry.initial.rng, "No draw without a legal target")
	assert_false(opened.player_options[MEDIC].has("ultimate"))
	for intent in [BattleIntent.action(opened.window, MEDIC, skill.id, BOSS),
			BattleIntent.ultimate(opened.window, MEDIC, skill.id, MEDIC),
			BattleIntent.ultimate(opened.window, BOSS, "boss_ultimate", MEDIC)]:
		assert_false(session.submit(intent).error.is_empty())
		assert_eq(session.checkpoint(), opened.state)
	var replacement := session.submit(BattleIntent.replacement(opened.window, STRIKER))
	assert_eq(replacement.error, "")
	assert_eq(_actions(replacement).map(func(f): return [f.source, f.selected_target]), [[MEDIC, "a:reserve"]])
	assert_eq(replacement.state.units[MEDIC].ultimate_counter.remaining, 1)
	assert_eq(_rows(replacement, "ultimate_inserted")[0].details.request.counter_source, source)


func test_counter_submits_a_fresh_request_after_queued_target_dies_in_prepare() -> void:
	var entry := _entry()
	_equip(entry, BOSS)
	var chosen: String = EnemyActionPattern.choose_target(entry.initial, entry.initial.allies).target
	entry.initial.units[chosen].hp = 1
	var reaction := Fixture.reaction("remove_counter_primary", "turn_started", "field",
		[{"left": "event.turn_kind", "compare": "eq", "right": "inserted"}],
		[Fixture.operation("request_damage", "power.holder", {"power_percent": 10000})])
	Fixture.give_reaction(entry.catalog, entry.catalog.unit(entry.initial.units[chosen].definition), reaction)
	var session := BattleSession.new(entry.initial, entry.catalog)
	var opened := session.begin()
	var hit := session.submit(BattleIntent.action(opened.window, MEDIC, "single", BOSS))
	assert_eq(hit.state.insertion_requests[0].selected_target, chosen)
	var inserted := session.complete_playback(hit.window.playback_id)
	assert_eq(inserted.error, "")
	assert_eq(inserted.state.units[chosen].hp, 0)
	var original: Dictionary = hit.state.insertion_requests[0]
	var rejected := _rows(inserted, "ultimate_rejected")
	assert_eq(rejected.map(func(r): return r.request_id), [original.request_id])
	assert_true(rejected[0].details.after_prepare)
	var fresh := _rows(inserted, "ultimate_checked")
	assert_eq(fresh.size(), 1)
	if fresh.is_empty(): return
	var request: Dictionary = fresh[0].details.request
	assert_ne(request.request_id, original.request_id)
	assert_ne(request.selected_target, chosen)
	assert_eq(request.counter_source, original.counter_source)
	assert_true(_rows(inserted, "ultimate_resumed")[0].sequence < fresh[0].sequence)
	assert_eq(_actions(inserted).map(func(f): return [f.request_id, f.selected_target]),
		[[request.request_id, request.selected_target]])
	assert_eq(inserted.state.units[BOSS].ultimate_counter.remaining, 1)


func test_rejected_immediate_counter_waits_for_next_playback_to_book_again() -> void:
	var entry := _entry()
	_equip(entry, MEDIC)
	var source := {"step": 0, "fact_sequence": 1, "attempt_id": "prior", "kind": "health_lost", "actor": MEDIC}
	_ready_at_checkpoint(entry, MEDIC, source)
	var chosen: String = EnemyActionPattern.choose_target(entry.initial, entry.initial.enemies).target
	entry.initial.units[chosen].hp = 1
	var reaction := Fixture.reaction("remove_primary_at_gap", "turn_started", "field",
		[{"left": "event.turn_kind", "compare": "eq", "right": "inserted"}],
		[Fixture.operation("request_damage", "power.holder", {"power_percent": 10000})])
	Fixture.give_reaction(entry.catalog, entry.catalog.unit(entry.initial.units[chosen].definition), reaction)
	var session := BattleSession.new(entry.initial, entry.catalog)
	var gap := session.begin()
	assert_eq(gap.window.kind, "action")
	assert_true(_actions(gap).is_empty())
	assert_eq(gap.state.units[MEDIC].ultimate_counter.remaining, 0)
	var rejected := _rows(gap, "ultimate_rejected")
	assert_eq(rejected.size(), 1)
	if rejected.is_empty(): return
	var target: String = BattleFormation.living(gap.state, "enemy")[0]
	var playback := session.submit(BattleIntent.action(gap.window, STRIKER, "single", target))
	assert_eq(playback.window.kind, "playback")
	assert_eq(playback.state.insertion_requests.size(), 1)
	var request: Dictionary = playback.state.insertion_requests[0]
	assert_ne(request.request_id, rejected[0].request_id)
	assert_ne(request.selected_target, chosen)
	assert_eq(request.counter_source, source)
	var cast := session.complete_playback(playback.window.playback_id)
	assert_eq(_actions(cast).map(func(f): return f.request_id), [request.request_id])
	assert_eq(cast.state.units[MEDIC].ultimate_counter.remaining, 1)


func test_immediate_counter_losing_its_last_target_at_prepare_publishes_terminal() -> void:
	var entry := _entry("res://tests/fixtures/ultimate_counter/encounter.tres")
	_equip(entry, MEDIC)
	var source := {"step": 0, "fact_sequence": 1, "attempt_id": "prior", "kind": "health_lost", "actor": MEDIC}
	_ready_at_checkpoint(entry, MEDIC, source)
	var reaction := Fixture.reaction("remove_last_primary", "turn_started", "field",
		[{"left": "event.turn_kind", "compare": "eq", "right": "inserted"}],
		[Fixture.operation("request_damage", "power.holder", {"power_percent": 10000})])
	Fixture.give_reaction(entry.catalog, entry.catalog.unit("boss"), reaction)
	entry.initial.units[BOSS].hp = 1
	var session := BattleSession.new(entry.initial, entry.catalog)
	var ended := session.begin()
	assert_eq(ended.error, "")
	assert_eq(ended.window.kind, "terminal")
	assert_eq(ended.state.winner, "ally")
	assert_eq(ended.state.units[MEDIC].ultimate_counter.remaining, 0)
	assert_eq(ended.state.units[MEDIC].ultimate_counter.ready_source, source)
	assert_true(_actions(ended).is_empty())
	assert_true(_rows(ended, "ultimate_rejected")[0].details.after_prepare)
