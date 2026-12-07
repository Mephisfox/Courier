extends GutTest
## @TestTier: silver
## @TestBasis: 插入回合入场与选招修复方案.md#验收

const F := preload("res://tests/support/battle_test_content.gd")
const DEFAULTS := preload("res://10_Content/NewGame/defaults.tres")
const ENCOUNTER := "res://10_Content/Battle/Encounters/regular.tres"
const MEDIC := "a:medic"
const BREAKER := "a:breaker"
const GUARD := "a:guard"
const BOSS := "e:boss"
const ENTRY_POWER := preload("res://10_Content/Battle/Powers/inserted_turn.tres")


func _room(party: Array = []) -> BattleEntry:
	if party.is_empty():
		party = DEFAULTS.party.map(func(member): return member.resource_path)
	var prepared := BattlePrepareRoom.prepare("charge_insertion", ENCOUNTER, {"party": party})
	assert_eq(prepared.error, "")
	return prepared.entry


func _regular_step(session: BattleSession, update: BattleUpdate) -> BattleUpdate:
	if update.window.kind == "playback":
		return session.complete_playback(update.window.playback_id)
	if update.window.side == "enemy":
		return session.submit(session.next_enemy_intent())
	var actor: String = update.window.actors.front()
	var option: Dictionary = update.player_options[actor].skill_1
	return session.submit(BattleIntent.action(update.window, actor, option.skill_id, BOSS))


func _first_enemy_action(session: BattleSession) -> BattleUpdate:
	var update := session.begin()
	for i in 12:
		if update.window == null or update.window.side == "enemy":
			break
		update = _regular_step(session, update)
	assert_eq(update.error, "")
	if update.window != null:
		assert_eq([update.window.kind, update.window.side], ["action", "enemy"])
	return update


func _assert_inserted_choice(update: BattleUpdate, actor: String) -> void:
	assert_eq(update.error, "")
	assert_eq([update.window.kind, update.window.side, update.window.turn_kind], ["action", "ally", "inserted"])
	assert_eq(update.window.actors, [actor])
	assert_eq(update.window.turn_ids, {actor: update.window.turn_id})
	var turn := BattleTurnState.active(update.state)
	assert_eq([turn.actor, turn.kind, turn.status, turn.id], [actor, "inserted", "open", update.window.turn_id])
	assert_eq(update.state.insert_turns.size(), 1)


func test_replacement_spends_the_marker_and_returns_control_to_the_inserted_actor() -> void:
	var entry := _room()
	var medic := entry.catalog.unit("medic")
	# A replacement triggers a legal derived skill by the waiting medic, spending her marker.
	var follow := BattleSkill.new()
	follow.id = "react_to_reserve"
	follow.display_name = follow.id
	follow.target_rule = BattleSkill.Target.SELF
	follow.power_cost = ENTRY_POWER
	follow.effects = [F.operation("change_charge", "action.actor", {"amount": 1})]
	F.give_power(entry.catalog, medic, F.event_power("reserve_response", "unit_entered", "field", [],
		[F.operation("request_action", "power.holder", {}, follow)]))
	assert_eq(entry.catalog.validation_error(), "")
	entry.initial.units[BREAKER].hp = 0
	entry.initial.units[MEDIC].charge = entry.initial.units[MEDIC].max_charge
	var session := BattleSession.new(entry.initial, entry.catalog)
	var opened := session.begin()
	var choice := session.submit(BattleIntent.insertion(opened.window, MEDIC))
	_assert_inserted_choice(choice, MEDIC)
	if choice.window == null or choice.window.turn_kind != BattleTurnState.INSERTED:
		return
	var slots: Dictionary = choice.player_options[MEDIC]
	assert_true(MEDIC in slots.get("ultimate", {}).get("targets", []))
	assert_true(BREAKER in choice.window.replacement_choices)
	var stale := BattleIntent.action(choice.window, MEDIC, "medic_ultimate", MEDIC)
	var swapped := session.submit(BattleIntent.replacement(choice.window, BREAKER))
	assert_eq(swapped.error, "")
	assert_true(swapped.facts.any(func(f): return f.kind == "unit_entered" and f.displaced_unit == BREAKER))
	assert_true(swapped.facts.any(func(f): return f.get("reason") == "skill_cost" and f.skill == follow.id))
	assert_true(F.starting_power(swapped.state.units[MEDIC], ENTRY_POWER.id).is_empty())
	assert_ne(session.submit(stale).error, "")
	assert_eq(session.checkpoint(), swapped.state)
	var finishes := swapped.facts.filter(func(f): return f.kind == "turn_finished" and f.turn_id == choice.window.turn_id)
	assert_eq(swapped.window.turn_id, choice.window.turn_id)
	assert_true(finishes.is_empty())
	assert_true(swapped.player_options[MEDIC].ultimate.targets.is_empty())
	assert_true(MEDIC in swapped.player_options[MEDIC].defend.targets)
	var defend := session.submit(BattleIntent.action(swapped.window, MEDIC, "recover", MEDIC))
	assert_eq(defend.error, "")
	var resumed := session.complete_playback(defend.window.playback_id)
	assert_eq(resumed.facts.filter(func(f): return f.kind == "turn_finished" and f.turn_id == choice.window.turn_id).size(), 1)
	assert_eq(resumed.window.turn_ids[MEDIC], opened.window.turn_ids[MEDIC])


func test_regular_enemy_ultimate_obeys_policy_budget_and_commits_only_the_selected_draw() -> void:
	var actor := "e:left"
	for scenario: Array in [[true, 0, "enemy_policy_u"], [false, 20, "flurry"], [false, 0, "single"]]:
		var has_price: bool = scenario[0]
		var budget: int = scenario[1]
		var expected: String = scenario[2]
		var entry := _room()
		entry.catalog.encounter = entry.catalog.encounter.duplicate() as BattleEncounter
		entry.catalog.encounter.enemy_order = ["left", "boss", "right"]
		var enemy := entry.catalog.unit("left")
		F.equip(entry.catalog, enemy, entry.catalog.skill("flurry"))
		var special := F.damage_skill("enemy_policy_u", 1, 5)
		special.skill_type = "ultimate"
		special.power_cost = ENTRY_POWER
		F.equip(entry.catalog, enemy, special)
		enemy.enemy_policy = BattleEnemyPolicy.new()
		enemy.enemy_policy.skill_order = ["ultimate", "skill_2", "skill_1"]
		enemy.enemy_policy.regular_energy_budget = budget
		if has_price:
			F.give_power(entry.catalog, enemy, ENTRY_POWER)
		assert_eq(entry.catalog.validation_error(), "")
		entry.initial.units[BOSS].merge({"hp": 5000, "max_hp": 5000}, true)
		entry.initial.units[actor].energy = entry.initial.units[actor].max_energy
		var session := BattleSession.new(entry.initial, entry.catalog)
		var gap := _first_enemy_action(session)
		var proposal := session.next_enemy_intent()
		assert_true(proposal != null)
		if proposal == null:
			return
		var draw := RandomNumberGenerator.new()
		draw.state = gap.state.rng
		var targets := BattleFormation.opponents(gap.state, actor)
		var target: String = targets[draw.randi_range(0, targets.size() - 1)]
		assert_eq([proposal.actor, proposal.skill, proposal.selected_target], [actor, expected, target])
		assert_eq(session.next_enemy_intent().to_dictionary(), proposal.to_dictionary())
		assert_eq(session.checkpoint().rng, gap.state.rng)
		var rejected := session.submit(BattleIntent.action(gap.window, actor, "single" if expected != "single" else special.id, target, "enemy_ai"))
		assert_ne(rejected.error, "")
		assert_eq(session.checkpoint(), gap.state)
		var cast := session.submit(proposal)
		assert_eq(cast.error, "")
		assert_eq(cast.state.rng, draw.state)
		assert_eq(cast.state.units[actor].enemy_round_budget.spent, entry.catalog.skill(expected).energy_cost)
		var price := cast.facts.filter(func(f): return f.get("reason") == "skill_cost")
		assert_eq(price.size(), 1 if has_price else 0)
		if has_price and price.size() == 1:
			assert_eq(price[0].power_instance_id, F.starting_power(gap.state.units[actor], ENTRY_POWER.id).instance_id)
		assert_true(cast.facts.any(func(f): return f.kind == "action_started" and f.action_kind == "enemy" and f.skill == expected))
		assert_true(cast.state.insert_turns.is_empty())


func test_roster_has_individual_caps_and_monsters_only_use_their_configured_resource() -> void:
	var entry := _room()
	var alternative := DEFAULTS.party.map(func(member): return member.resource_path)
	alternative[0] = "res://10_Content/Characters/Ally/塞琳/character.tres"
	alternative[1] = "res://10_Content/Characters/Ally/罗恩/character.tres"
	var alternate_entry := _room(alternative)
	var caps := {"guard": 90, "breaker": 95, "striker": 98, "medic": 100, "warden": 102, "reserve": 105, "duelist": 110}
	for room: BattleEntry in [entry, alternate_entry]:
		var run := F.candidate(room.initial, room.catalog)
		assert_eq(room.catalog.powers.count(ENTRY_POWER), 1)
		assert_true(ENTRY_POWER.operations.is_empty())
		for actor: String in room.party:
			assert_eq(room.catalog.unit(actor).inserted_turn_power, ENTRY_POWER)
			var id := "a:" + actor
			assert_eq(run.table.units[id].insertion_mode, "charge")
			assert_eq(run.table.units[id].max_charge, caps[actor])
			assert_eq(Resolve_Charge.add(run, id, 150).actual, caps[actor])
			assert_false(run.table.units[id].has("ultimate_counter"))
		for id: String in ["e:left", "e:right", BOSS]:
			assert_eq(room.catalog.unit(run.table.units[id].definition).inserted_turn_power, ENTRY_POWER if id == BOSS else null)
			assert_eq(run.table.units[id].insertion_mode, "counter" if id == BOSS else "none")
			assert_eq(Resolve_Charge.add(run, id, 100).actual, 0)
			F.change_energy(run, id, id, -5)
			assert_eq(run.table.units[id].charge, 0)
			assert_eq(run.table.units[id].has("ultimate_counter"), id == BOSS)

	var duelist := "a:duelist"
	for balance: int in [100, 110]:
		alternate_entry.initial.units[duelist].charge = balance
		var session := BattleSession.new(alternate_entry.initial, alternate_entry.catalog)
		var opened := session.begin()
		var option: Dictionary = opened.player_options[duelist].skill_1
		var cast := session.submit(BattleIntent.action(opened.window, duelist, option.skill_id, BOSS))
		assert_eq(cast.error, "")
		if cast.window == null:
			return
		var insert := BattleIntent.insertion(cast.window, duelist)
		var result := session.submit(insert)
		assert_eq(result.error.is_empty(), balance == 110)
		if balance == 110:
			var paid := session.complete_playback(cast.window.playback_id)
			assert_eq(paid.error, "")
			assert_eq(paid.state.units[duelist].charge, 0)


func test_medic_without_u_queues_heal_between_enemy_moves_then_enemy_resumes() -> void:
	var entry := _room()
	var medic := entry.catalog.unit("medic")
	# An optional, old equipped U must never be required to publish or use the three ordinary skills.
	var slot := medic.equipped_skill("ultimate")
	if slot != null:
		medic.skills.erase(slot)
	assert_eq(entry.catalog.validation_error(), "")
	entry.initial.units[MEDIC].charge = 100
	entry.initial.units[BOSS].merge({"hp": 5000, "max_hp": 5000, "base_attack": 1}, true)
	entry.initial.units[BREAKER].merge({"energy": 0, "hp": 65}, true)
	var session := BattleSession.new(entry.initial, entry.catalog)
	var enemy := _first_enemy_action(session)
	if enemy.window == null:
		return
	var first := session.submit(session.next_enemy_intent())
	assert_eq(first.error, "")
	var health: int = first.state.units[BREAKER].hp
	var energy: int = first.state.units[BREAKER].energy
	var caster_energy: int = first.state.units[MEDIC].energy
	assert_true(energy + 18 <= first.state.units[BREAKER].max_energy)
	var intent := BattleIntent.insertion(first.window, MEDIC)
	assert_false(intent.to_dictionary().has("skill"))
	assert_false(intent.to_dictionary().has("selected_target"))
	var queued := session.submit(intent)
	assert_eq(queued.error, "")
	assert_eq(queued.kind, "reservation")
	assert_true(F.starting_power(queued.state.units[MEDIC], ENTRY_POWER.id).is_empty())
	assert_eq([queued.state.units[MEDIC].charge, queued.state.units[MEDIC].energy], [100, caster_energy])
	assert_true(queued.facts.is_empty())
	var duplicate := session.submit(BattleIntent.insertion(queued.window, MEDIC))
	assert_ne(duplicate.error, "")
	var choice := session.complete_playback(first.window.playback_id)
	_assert_inserted_choice(choice, MEDIC)
	assert_eq(choice.window.round_id, first.window.round_id)
	assert_eq([choice.state.units[MEDIC].charge, choice.state.units[MEDIC].energy], [0, caster_energy])
	for action_slot: String in ["skill_1", "skill_2", "defend"]:
		assert_true(choice.player_options[MEDIC].has(action_slot))
	assert_false(choice.player_options[MEDIC].has("ultimate"))
	assert_false(choice.facts.any(func(f): return f.kind == "action_started"))
	var healed := session.submit(BattleIntent.action(choice.window, MEDIC, "medic_heal", BREAKER))
	assert_eq(healed.error, "")
	assert_eq([healed.state.units[MEDIC].charge, healed.state.units[MEDIC].energy], [20, caster_energy - 20])
	assert_eq(healed.state.units[BREAKER].energy, energy + 18)
	assert_true(healed.state.units[BREAKER].hp > health)
	assert_eq(BattleTurnState.active(healed.state).kind, "inserted")
	var after := session.complete_playback(healed.window.playback_id)
	assert_eq(after.error, "")
	assert_eq(after.window.round_id, first.window.round_id)
	assert_eq([after.window.kind, after.window.side, session.next_enemy_intent().actor], ["action", "enemy", "e:left"])
	assert_eq(after.state.units[MEDIC].energy, caster_energy - 20, "Inserted Finish grants no regular recovery")


func test_own_pending_finish_buff_applies_to_immediate_insert_and_its_followup() -> void:
	var entry := _room()
	var follow := F.damage_skill("insert_follow", 1, 100)
	var instant := F.damage_skill("insert_with_follow", 1, 100)
	instant.skill_type = "skill_2"
	instant.immediate = true
	instant.effects.append(F.operation("request_action", "action.selected_target", {}, follow))
	F.equip(entry.catalog, entry.catalog.unit("breaker"), instant)
	var buff := BattlePowerDefinition.new()
	buff.id = "until_own_finish"
	buff.display_name = buff.id
	buff.duration_clock = "turn_finish"
	buff.duration = 1
	buff.operations = [F.operation("modify_attack", "power.holder", {"bonus": 23})]
	F.give_power(entry.catalog, entry.catalog.unit("breaker"), buff)
	assert_eq(entry.catalog.validation_error(), "")
	entry.initial.units[BREAKER].merge({"charge": 95, "base_attack": 20}, true)
	entry.initial.units[BOSS].merge({"hp": 2000, "max_hp": 2000, "energy": 0, "base_defense": 0}, true)
	var session := BattleSession.new(entry.initial, entry.catalog)
	var opened := session.begin()
	assert_eq(opened.player_options[BREAKER].mode, "regular")
	var regular := session.submit(BattleIntent.action(opened.window, BREAKER, "breaker_single", BOSS))
	assert_eq(regular.error, "")
	assert_eq(regular.state.turns[BREAKER].status, BattleTurnState.FINISH)
	var reserved := session.submit(BattleIntent.insertion(regular.window, BREAKER))
	assert_eq(reserved.error, "")
	var choice := session.complete_playback(regular.window.playback_id)
	_assert_inserted_choice(choice, BREAKER)
	var inserted := session.submit(BattleIntent.action(choice.window, BREAKER, instant.id, BOSS))
	assert_eq(inserted.error, "")
	var starts := inserted.facts.filter(func(f): return f.kind == "action_started")
	var hits := inserted.facts.filter(func(f): return f.kind == "hit")
	var inserted_id := BattleTurnState.turn_id(inserted.state)
	assert_eq(starts.map(func(f): return [f.skill, f.turn_id]), [[instant.id, inserted_id], [follow.id, inserted_id]])
	assert_ne(inserted_id, regular.state.turns[BREAKER].id)
	assert_eq(hits.map(func(f): return f.base_damage), [43, 43])
	assert_false(F.starting_power(inserted.state.units[BREAKER], buff.id).is_empty())
	assert_eq(inserted.state.units[BREAKER].charge, 0)
	var after := session.complete_playback(inserted.window.playback_id)
	assert_eq(after.error, "")
	assert_eq(after.window.kind, "action")
	assert_false(BREAKER in after.window.actors)
	var finishes := after.facts.filter(func(f): return f.kind == "turn_finished" and f.actor == BREAKER)
	assert_eq(finishes.map(func(f): return f.turn_kind), ["inserted", "regular"])
	assert_true(F.starting_power(after.state.units[BREAKER], buff.id).is_empty())


func test_explicit_insertion_preserves_an_open_turn_and_its_spent_immediate_defend() -> void:
	for during_playback: bool in [true, false]:
		var entry := _room()
		entry.initial.units[GUARD].charge = 90
		var session := BattleSession.new(entry.initial, entry.catalog)
		var opened := session.begin()
		var id: String = opened.window.turn_ids[GUARD]
		var ordinary := session.submit(BattleIntent.action(opened.window, GUARD, "guard", MEDIC))
		assert_eq(ordinary.error, "")
		var choice := ordinary if during_playback else session.complete_playback(ordinary.window.playback_id)
		var options: Dictionary = choice.player_options[GUARD]
		if not during_playback:
			assert_eq(options.mode, "regular")
			assert_true(options.defend.targets.is_empty())
			assert_true(options.end_turn)
		var submitted := session.submit(BattleIntent.insertion(choice.window, GUARD))
		assert_eq(submitted.error, "")
		if submitted.window == null:
			return
		var inserted := submitted
		if during_playback:
			assert_eq(submitted.kind, "reservation")
			assert_eq(submitted.state.units[GUARD].charge, 90)
			inserted = session.complete_playback(submitted.window.playback_id)
		_assert_inserted_choice(inserted, GUARD)
		assert_true(MEDIC in inserted.player_options[GUARD].defend.targets)
		assert_ne(inserted.window.turn_id, id)
		assert_eq(inserted.state.units[GUARD].charge, 0)
		var defense := session.submit(BattleIntent.action(inserted.window, GUARD, "guard", MEDIC))
		assert_eq(defense.error, "")
		var resumed := session.complete_playback(defense.window.playback_id)
		assert_eq(resumed.error, "")
		assert_eq(resumed.window.turn_ids[GUARD], id)
		assert_true(resumed.state.turns[GUARD].used_skills.has("guard"))
		assert_true(resumed.player_options[GUARD].defend.targets.is_empty())
		assert_true(resumed.player_options[GUARD].end_turn)
		assert_true(BOSS in resumed.player_options[GUARD].skill_1.targets)
		assert_false(resumed.facts.any(func(f): return f.kind == "turn_finished" and f.turn_id == id))


func test_insertion_prepare_can_make_heal_unavailable_and_medic_can_defend_instead() -> void:
	var entry := _room()
	var drain := F.event_power("prepare_drain", "turn_started", "target", [],
		[F.operation("change_energy", "power.holder", {"amount": -16})])
	F.give_power(entry.catalog, entry.catalog.unit("medic"), drain)
	assert_eq(entry.catalog.validation_error(), "")
	entry.initial.units[MEDIC].charge = 100
	var session := BattleSession.new(entry.initial, entry.catalog)
	var opened := session.begin()
	assert_eq(opened.state.units[MEDIC].energy, 24)
	var regular := session.submit(BattleIntent.action(opened.window, MEDIC, "single", BOSS))
	var queued := session.submit(BattleIntent.insertion(regular.window, MEDIC))
	assert_eq(queued.error, "")
	var choice := session.complete_playback(regular.window.playback_id)
	_assert_inserted_choice(choice, MEDIC)
	var receipt_order := choice.trace.filter(func(row): return row.kind in ["insertion_charge_paid", "power_changed", "turn_started"])
	assert_eq(receipt_order.map(func(row): return row.kind), ["insertion_charge_paid", "power_changed", "turn_started"])
	var marker := F.starting_power(choice.state.units[MEDIC], ENTRY_POWER.id)
	assert_eq(marker.get("remaining_duration"), 2)
	assert_ne(session.complete_playback(regular.window.playback_id).error, "")
	assert_eq(session.checkpoint(), choice.state)
	assert_eq([choice.state.units[MEDIC].energy, choice.state.units[MEDIC].charge], [8, 16],
		"The full slot is spent before Prepare drains 16 energy and recharges 16")
	assert_true(choice.player_options[MEDIC].skill_2.targets.is_empty())
	var invalid := session.submit(BattleIntent.action(choice.window, MEDIC, "medic_heal", BREAKER))
	assert_ne(invalid.error, "")
	assert_eq(session.checkpoint(), choice.state)
	var defend := session.submit(BattleIntent.action(choice.window, MEDIC, "recover", MEDIC))
	assert_eq(defend.error, "")
	assert_eq(F.starting_power(defend.state.units[MEDIC], ENTRY_POWER.id), marker)
	assert_eq([defend.state.units[MEDIC].energy, defend.state.units[MEDIC].charge], [18, 26])
	var after := session.complete_playback(defend.window.playback_id)
	assert_eq(after.error, "")
	assert_true(after.state.insert_turns.is_empty())
	# Her paused regular Turn was waiting for Finish when she entered.
	assert_eq(F.starting_power(after.state.units[MEDIC], ENTRY_POWER.id).get("remaining_duration"), 1)


func test_inserted_turn_power_refreshes_and_expires_on_two_own_regular_finishes() -> void:
	var entry := _room()
	for unit: Dictionary in entry.initial.units.values():
		unit.merge({"hp": 10000, "max_hp": 10000}, true)
	entry.initial.units[MEDIC].charge = 100
	var recharge := BattleSkill.new()
	recharge.id = "recharge_medic"
	recharge.display_name = recharge.id
	recharge.skill_type = "skill_2"
	recharge.target_rule = BattleSkill.Target.ALLY
	recharge.effects = [F.operation("change_charge", "action.selected_target", {"amount": 100})]
	F.equip(entry.catalog, entry.catalog.unit("breaker"), recharge)
	var session := BattleSession.new(entry.initial, entry.catalog)
	var opened := session.begin()
	var regular := session.submit(BattleIntent.action(opened.window, MEDIC, "single", BOSS))
	var queued := session.submit(BattleIntent.insertion(regular.window, MEDIC))
	assert_eq(queued.error, "")
	var first := session.complete_playback(regular.window.playback_id)
	var defense := session.submit(BattleIntent.action(first.window, MEDIC, "recover", MEDIC))
	var resumed := session.complete_playback(defense.window.playback_id)
	assert_eq(F.starting_power(resumed.state.units[MEDIC], ENTRY_POWER.id).get("remaining_duration"), 1)
	var charged := session.submit(BattleIntent.action(resumed.window, BREAKER, recharge.id, MEDIC))
	assert_eq(session.submit(BattleIntent.insertion(charged.window, MEDIC)).error, "")
	var refreshed := session.complete_playback(charged.window.playback_id)
	var marker := F.starting_power(refreshed.state.units[MEDIC], ENTRY_POWER.id)
	assert_eq([marker.get("layers"), marker.get("remaining_duration")], [1, 2])
	assert_eq(refreshed.state.units[MEDIC].powers.values().filter(func(p): return p.definition == ENTRY_POWER.id).size(), 1)
	defense = session.submit(BattleIntent.action(refreshed.window, MEDIC, "recover", MEDIC))
	var update := session.complete_playback(defense.window.playback_id)
	assert_eq(F.starting_power(update.state.units[MEDIC], ENTRY_POWER.id), marker)
	var own_finishes := 0
	for step in 80:
		update = _regular_step(session, update)
		assert_eq(update.error, "")
		if update.window == null:
			return
		for fact: Dictionary in update.facts:
			if fact.kind == "turn_finished" and fact.actor == MEDIC and fact.turn_kind == "regular":
				own_finishes += 1
		var held := F.starting_power(update.state.units[MEDIC], ENTRY_POWER.id)
		if own_finishes == 2:
			assert_true(held.is_empty())
			assert_true(update.facts.any(func(f): return f.kind == "power_expired" and f.power_instance_id == marker.instance_id))
			break
		assert_eq(held.get("remaining_duration"), 2 - own_finishes)
	assert_eq(own_finishes, 2)
	for step in 80:
		if update.window.kind == "action" and MEDIC in update.window.actors:
			break
		update = _regular_step(session, update)
		if update.window == null or update.window.kind == "terminal":
			break
	assert_true(update.window != null and MEDIC in update.window.actors)
	if update.window == null or MEDIC not in update.window.actors:
		return
	assert_true(update.player_options[MEDIC].ultimate.targets.is_empty())
	var denied := session.submit(BattleIntent.action(update.window, MEDIC, "medic_ultimate", MEDIC))
	assert_ne(denied.error, "")
	assert_eq(session.checkpoint(), update.state)


func test_medic_ultimate_needs_her_own_marker_and_a_legal_target() -> void:
	var entry := _room()
	var run := F.candidate(entry.initial, entry.catalog)
	var foreign := F.mount(run, MEDIC, GUARD, ENTRY_POWER)
	var session := BattleSession.new(run.table, entry.catalog)
	var opened := session.begin()
	assert_eq(opened.player_options[MEDIC].ultimate.targets, [])
	assert_eq(opened.state.units[MEDIC].powers[foreign.key].source, GUARD)
	var denied := session.submit(BattleIntent.action(opened.window, MEDIC, "medic_ultimate", MEDIC))
	assert_ne(denied.error, "")
	assert_eq(session.checkpoint(), opened.state)
	F.mount(run, MEDIC, MEDIC, ENTRY_POWER)
	session = BattleSession.new(run.table, entry.catalog)
	opened = session.begin()
	assert_true(MEDIC in opened.player_options[MEDIC].ultimate.targets)
	denied = session.submit(BattleIntent.action(opened.window, MEDIC, "medic_ultimate", BOSS))
	assert_ne(denied.error, "")
	assert_eq(session.checkpoint(), opened.state)


func test_free_enemy_action_gap_yields_control_to_medic_then_resumes_the_same_enemy() -> void:
	var entry := _room()
	entry.initial.units[BOSS].merge({"hp": 5000, "max_hp": 5000}, true)
	entry.initial.units[MEDIC].charge = 100
	var session := BattleSession.new(entry.initial, entry.catalog)
	var gap := _first_enemy_action(session)
	if gap.window == null:
		return
	var expected := session.next_enemy_intent()
	assert_eq(gap.window.playback_id, "")
	var choice := session.submit(BattleIntent.insertion(gap.window, MEDIC))
	_assert_inserted_choice(choice, MEDIC)
	assert_eq(choice.kind, "publication")
	assert_eq(choice.state.units[MEDIC].charge, 0)
	assert_eq(choice.window.round_id, gap.window.round_id)
	assert_eq(session.next_enemy_intent(), null)
	var wrong_actor := session.submit(BattleIntent.action(choice.window, BREAKER, "breaker_single", BOSS))
	assert_ne(wrong_actor.error, "")
	var wrong_turn := BattleIntent.action(choice.window, MEDIC, "recover", MEDIC)
	wrong_turn.turn_id = gap.window.turn_id
	assert_ne(session.submit(wrong_turn).error, "")
	assert_eq(session.checkpoint(), choice.state)
	var cast := session.submit(BattleIntent.action(choice.window, MEDIC, "recover", MEDIC))
	assert_eq(cast.error, "")
	var resumed := session.complete_playback(cast.window.playback_id)
	assert_eq([resumed.window.side, resumed.window.turn_id], ["enemy", gap.window.turn_id])
	assert_eq(session.next_enemy_intent().actor, expected.actor)


func test_queued_actor_that_loses_charge_is_skipped_and_the_next_actor_enters() -> void:
	var entry := _room()
	var drain := BattleSkill.new()
	drain.id = "drain_queued_ally"
	drain.display_name = drain.id
	drain.skill_type = "skill_2"
	drain.target_rule = BattleSkill.Target.ALLY
	drain.effects = [F.operation("change_charge", "action.selected_target", {"amount": -1})]
	F.equip(entry.catalog, entry.catalog.unit("medic"), drain)
	for actor: String in [MEDIC, BREAKER, GUARD]:
		entry.initial.units[actor].charge = entry.initial.units[actor].max_charge
	var session := BattleSession.new(entry.initial, entry.catalog)
	var opened := session.begin()
	var regular := session.submit(BattleIntent.action(opened.window, MEDIC, "single", BOSS))
	for actor: String in [MEDIC, BREAKER, GUARD]:
		assert_eq(session.submit(BattleIntent.insertion(regular.window, actor)).error, "")
	var first := session.complete_playback(regular.window.playback_id)
	_assert_inserted_choice(first, MEDIC)
	var drained := session.submit(BattleIntent.action(first.window, MEDIC, drain.id, BREAKER))
	assert_eq(drained.error, "")
	var next := session.complete_playback(drained.window.playback_id)
	_assert_inserted_choice(next, GUARD)
	assert_eq(next.state.units[BREAKER].charge, 94)
	assert_true(F.starting_power(next.state.units[BREAKER], ENTRY_POWER.id).is_empty())
	assert_false(next.facts.any(func(f): return f.kind == "turn_started" and f.actor == BREAKER))
	assert_true(next.trace.any(func(r): return r.kind == "insertion_rejected" and r.details.request.actor == BREAKER))


func test_boss_inserts_fixed_skill_after_three_own_regular_finishes() -> void:
	var entry := _room()
	assert_eq(entry.catalog.unit("boss").counter_skill.power_cost, ENTRY_POWER)
	for unit: Dictionary in entry.initial.units.values():
		unit.merge({"hp": 10000, "max_hp": 10000}, true)
	entry.initial.units[MEDIC].charge = 100
	var session := BattleSession.new(entry.initial, entry.catalog)
	var update := session.begin()
	var counts: Array = []
	var finishes := 0
	for i in 130:
		for fact: Dictionary in update.facts:
			if fact.kind == "turn_finished" and fact.actor == BOSS and fact.turn_kind == "regular":
				finishes += 1
			if fact.kind == "ultimate_counter_changed" and fact.target == BOSS:
				counts.append(fact.remaining)
			if fact.kind == "action_started" and fact.action_kind == "insertion":
				assert_eq([finishes, fact.source, fact.skill], [3, BOSS, "boss_ultimate"])
		if counts.size() == 4:
			break
		if update.window == null or update.window.kind == "terminal":
			break
		update = _regular_step(session, update)
	assert_eq(update.error, "")
	assert_eq(counts, [2, 1, 0, 3])
	assert_true(update.facts.any(func(f): return f.kind == "action_finished" and f.skill == "boss_ultimate"))
	assert_eq(update.state.units[BOSS].ultimate_counter.remaining, 3)
	var boss_turn_id := BattleTurnState.turn_id(update.state)
	var steps := update.facts.filter(func(f): return (f.kind == "ultimate_counter_changed" and f.remaining == 3) \
		or (f.kind == "power_changed" and f.target == BOSS) \
		or (f.kind in ["turn_started", "action_started"] and f.turn_id == boss_turn_id))
	assert_eq(steps.map(func(f): return f.kind), ["ultimate_counter_changed", "power_changed", "turn_started", "power_changed", "action_started"])
	if steps.size() == 5:
		assert_eq([steps[1].after.definition, steps[1].after.source, steps[1].after.holder], [ENTRY_POWER.id, BOSS, BOSS])
		assert_eq([steps[3].reason, steps[3].before, steps[3].after], ["skill_cost", steps[1].after, {}])
		assert_eq([steps[3].action_id, steps[3].skill], [steps[4].action_id, "boss_ultimate"])
	assert_true(F.starting_power(update.state.units[BOSS], ENTRY_POWER.id).is_empty())
	var queued := session.submit(BattleIntent.insertion(update.window, MEDIC))
	assert_eq(queued.error, "")
	assert_eq(BattleTurnState.turn_id(queued.state), boss_turn_id)
	assert_eq(queued.state.units[MEDIC].charge, 100)
	var medic := session.complete_playback(update.window.playback_id)
	_assert_inserted_choice(medic, MEDIC)
	var turns := medic.facts.filter(func(f): return f.kind in ["turn_finished", "turn_started"])
	assert_eq(turns.map(func(f): return [f.kind, f.actor]), [["turn_finished", BOSS], ["turn_started", MEDIC]])
	assert_ne(session.complete_playback(update.window.playback_id).error, "")
	assert_eq(session.checkpoint(), medic.state)


func test_pending_insertions_keep_arrival_order_across_action_and_playback_then_resume_enemy() -> void:
	var entry := _room()
	entry.initial.units[BOSS].merge({"hp": 5000, "max_hp": 5000}, true)
	for actor: String in [MEDIC, BREAKER, GUARD]:
		entry.initial.units[actor].charge = entry.initial.units[actor].max_charge
	var session := BattleSession.new(entry.initial, entry.catalog)
	var enemy := _first_enemy_action(session)
	if enemy.window == null:
		return
	var ordinary := session.submit(BattleIntent.action(enemy.window, GUARD, "guard", GUARD))
	assert_ne(ordinary.error, "", "An ally cannot turn an enemy window into a free regular action")
	var parent := session.submit(session.next_enemy_intent())
	assert_eq(session.submit(BattleIntent.insertion(parent.window, MEDIC)).error, "")
	assert_eq(session.submit(BattleIntent.insertion(parent.window, BREAKER)).error, "")
	var first := session.complete_playback(parent.window.playback_id)
	_assert_inserted_choice(first, MEDIC)
	assert_ne(session.submit(BattleIntent.insertion(first.window, BREAKER)).error, "")
	var third := session.submit(BattleIntent.insertion(first.window, GUARD))
	_assert_inserted_choice(third, MEDIC)
	assert_eq(third.window.turn_id, first.window.turn_id)
	var previous := session.submit(BattleIntent.action(third.window, MEDIC, "recover", MEDIC))
	for actor: String in [BREAKER, GUARD]:
		var receipt := previous.window.playback_id
		var next := session.complete_playback(receipt)
		_assert_inserted_choice(next, actor)
		var stale := session.complete_playback(receipt)
		assert_ne(stale.error, "")
		assert_eq(session.checkpoint(), next.state)
		var defense: Dictionary = next.player_options[actor].defend
		previous = session.submit(BattleIntent.action(next.window, actor, defense.skill_id, actor))
		assert_eq(previous.error, "")
	var resumed := session.complete_playback(previous.window.playback_id)
	assert_eq([resumed.window.kind, resumed.window.side, resumed.window.round_id], ["action", "enemy", enemy.window.round_id])
	assert_true(resumed.state.insert_turns.is_empty())
	assert_true(resumed.state.insertion_requests.is_empty())
