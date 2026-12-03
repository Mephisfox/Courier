extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 2] Verify authored cross-domain effects and nested responses through the production session
## @GenChain: [Prepared content and one legal intent] -> (settle payment, reads, writes and child responses) -> [Committed values, causal identities and resumed opportunity]
## @GenUnit: Return: Actual recovery, damage, resource and insertion records against independent predictions
## @Invariant: Authority: Domain-kernel acceptance | LegalPath: Submit through the normal Session | Never: Inject a second execution path
## @TestTier: silver
## @TestBasis: BattleRoom 领域函数内核治理方案.md

const DEFAULTS := preload("res://10_Content/NewGame/defaults.tres")
const FLURRY := preload("res://10_Content/Battle/Skills/flurry.tres")
const CHARM := preload("res://10_Content/Battle/Powers/return_breath.tres")
const FIXTURE := preload("res://tests/support/battle_test_content.gd")
const ENCOUNTER := "res://10_Content/Battle/Encounters/regular.tres"


func _entry() -> BattleEntry:
	var party := DEFAULTS.party.map(func(member: CharacterDefinition): return member.resource_path)
	var result := BattlePrepareRoom.prepare("domain_acceptance", ENCOUNTER, {"party": party})
	assert_eq(result.error, "")
	return result.entry


func test_medic_payment_capped_recovery_and_healing_go_through_one_session() -> void:
	var entry := _entry()
	var state := entry.initial.duplicate(true)
	var healer: Dictionary = state.units["a:medic"]
	var target: Dictionary = state.units["a:striker"]
	healer.energy = 40
	healer.charge = 0
	target.hp = 5
	target.energy = int(target.max_energy) - 3
	target.charge = 0
	var session := BattleSession.new(state, entry.catalog)
	var opened := session.begin()
	assert_eq(opened.error, "")
	var cast := session.submit(BattleIntent.action(session.current_opportunity(), "a:medic", "medic_heal", "a:striker"))
	assert_eq(cast.error, "")
	var writes: Array = []
	for fact in cast.facts:
		if fact.kind == "energy_changed":
			writes.append([fact.recipient, fact.actual_energy])
		if fact.kind == "health_restored":
			writes.append([fact.recipient, fact.actual_healing])
	assert_eq(writes, [["a:medic",-20],["a:striker",3],["a:striker",24]])
	if cast.error.is_empty():
		assert_eq([cast.state.units["a:medic"].charge, cast.state.units["a:striker"].charge], [20,3])
	print("Medic writes ", writes)


func test_authored_flurry_and_return_charm_prediction() -> void:
	var entry := _entry()
	var actor := entry.catalog.unit("striker")
	FIXTURE.equip(entry.catalog, actor, FLURRY)
	FIXTURE.give_power(entry.catalog, entry.catalog.unit("boss"), CHARM)
	var rebuilt := BattleBuildInitialState.build(entry.party, "prediction", entry.catalog)
	assert_eq(rebuilt.error, "")
	var state: Dictionary = rebuilt.state
	var target: Dictionary = state.units["e:boss"]
	target.energy = 32
	target.max_energy = 40
	target.hp = 300
	target.max_hp = 300
	target.base_defense = 0
	state.units["a:striker"].energy = 40
	state.units["a:striker"].base_attack = 50
	var session := BattleSession.new(state, entry.catalog)
	assert_eq(session.begin().error, "")
	var cast := session.submit(BattleIntent.action(session.current_opportunity(), "a:striker", FLURRY.id, "e:boss"))
	assert_eq(cast.error, "")
	var events: Array = []
	for fact in cast.facts:
		if fact.get("recipient") != "e:boss":
			continue
		if fact.kind == "energy_changed":
			events.append(["energy", fact.actual_energy, fact.energy])
		elif fact.kind == "health_lost":
			events.append(["hp", fact.actual_damage])
	assert_eq(events, [["energy",-12,20],["hp",25],["energy",4,24],["energy",-12,12],["hp",25]])
	print("Flurry and Return Charm observed ", events)


func test_damage_response_returns_to_the_original_segment_before_the_second_starts() -> void:
	var entry := _entry()
	var counter := FIXTURE.reaction("return_one_hit", "health_lost", "target", [],
		[FIXTURE.operation("deal_damage", "event.source", {"power_percent": 20})])
	counter.once_per = "action"
	FIXTURE.give_reaction(entry.catalog, entry.catalog.unit("boss"), counter)
	var rebuilt := BattleBuildInitialState.build(entry.party, "nested_hit", entry.catalog)
	assert_eq(rebuilt.error, "")
	var state: Dictionary = rebuilt.state
	state.units["a:striker"].energy = 40
	var session := BattleSession.new(state, entry.catalog)
	assert_eq(session.begin().error, "")
	var result := session.submit(BattleIntent.action(session.current_opportunity(), "a:striker", "flurry", "e:boss"))
	assert_eq(result.error, "")
	var lost := result.facts.filter(func(fact): return fact.kind == "health_lost")
	var completed := result.facts.filter(func(fact): return fact.kind == "damage_finished")
	assert_eq(lost.map(func(fact): return fact.recipient), ["e:boss", "a:striker", "e:boss"])
	if lost.size() != 3:
		return
	assert_ne(lost[0].damage_id, lost[1].damage_id)
	assert_eq(lost[1].operation_source.trigger_fact_sequence, lost[0].fact_sequence)
	assert_eq(completed.map(func(fact): return fact.damage_id), [lost[1].damage_id, lost[0].damage_id, lost[2].damage_id])
	assert_eq(lost.map(func(fact): return fact.operation_source.segment), [1, 1, 2])
	print("Nested hit recipients, then completion ids ", lost.map(func(fact): return fact.recipient),
		completed.map(func(fact): return fact.damage_id))


func test_author_prediction_medic_ultimate_targets_exhausted_ally() -> void:
	var entry := _entry()
	var power := entry.catalog.exhaustion
	FIXTURE.give_power(entry.catalog, entry.catalog.unit("striker"), power)
	var rebuilt := BattleBuildInitialState.build(entry.party, "exhausted_ally", entry.catalog)
	assert_eq(rebuilt.error, "")
	var state: Dictionary = rebuilt.state
	state.units["a:medic"].charge = 100
	state.units["a:striker"].energy = 0
	state.units["a:striker"].charge = 0
	state.units["a:striker"].hp = 10
	var session := BattleSession.new(state, entry.catalog)
	assert_eq(session.begin().error, "")
	var result := session.submit(BattleIntent.ultimate(session.current_opportunity(), "a:medic", "medic_ultimate", "a:striker"))
	assert_eq(result.error, "")
	if not result.error.is_empty():
		return
	var healing := result.facts.filter(func(fact): return fact.kind == "health_restored")
	var recovered := result.facts.filter(func(fact): return fact.kind == "energy_changed" and fact.recipient == "a:striker")
	assert_eq(healing.map(func(fact): return [fact.recipient, fact.actual_healing, fact.turn_kind]), [["a:striker",55,"inserted"]])
	assert_true(recovered.is_empty())
	var observed: Array = [result.state.units["a:medic"].charge, result.state.units["a:striker"].energy,
		result.state.units["a:striker"].charge, result.state.units["a:striker"].hp]
	assert_eq(observed, [0,0,0,65])
	var resumed := session.complete_playback(result.window.playback_id)
	assert_eq(resumed.error, "")
	assert_true("a:medic" in resumed.window.actors)
	print("Medic ultimate / exhaustion ", observed, " resumed window ", resumed.window.kind)
