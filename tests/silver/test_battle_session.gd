extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 7] Verify publication, inserted turns, opportunity admission and isolated attempts
## @GenChain: [Authored encounters, playback windows and test reactions] -> (submit decisions, reservations and completions) -> [Session and Progression assertions]
## @GenUnit: Return: Recorded Flat GUT assertions for candidate publication and handoffs
## @Invariant: Authority: Session transaction regression checks | LegalPath: Use normal session inputs and isolated test catalogs | Never: Write a World archive
## @TestTier: silver
## @TestBasis: Battle 回合与技能重写方案.md

const ENCOUNTER := "res://10_Content/Battle/Encounters/GuardDemo/guard_demo.tres"
const REGULAR := "res://10_Content/Battle/Encounters/regular.tres"
const DEFAULTS := "res://10_Content/NewGame/defaults.tres"
const Fixture := preload("res://tests/support/battle_test_content.gd")
const BattleTraceExport := preload("res://tests/support/battle_trace_export.gd")
const STRIKER := "a:striker"
const GUARD := "a:guard"
const MEDIC := "a:medic"
const BOSS := "e:boss"


func test_encounter_binds_entry_overrides_without_changing_enemy_policy() -> void:
	var demo := _prepare()
	var regular := _prepare(REGULAR)
	if demo == null or regular == null:
		return
	var policy := demo.catalog.unit("boss").enemy_policy
	if not _check(policy != null and policy == regular.catalog.unit("boss").enemy_policy,
			"Both encounters load the same authored boss policy"):
		return
	assert_eq(policy.skill_order, ["skill_2", "skill_1"])
	assert_eq(demo.catalog.unit("boss").skill_id("ultimate"), "boss_ultimate")
	assert_eq(demo.initial["units"][GUARD]["hp"], 8)
	assert_eq(regular.initial["units"][GUARD]["hp"], regular.initial["units"][GUARD]["max_hp"])
	var session := BattleSession.new(demo.initial, demo.catalog)
	var begun := session.begin()
	var participants := _records(begun, "participants")
	if _check(participants.size() == 1, "Battle records its prepared participants once"):
		assert_eq(participants[0]["details"]["units"][GUARD]["hp"], demo.initial["units"][GUARD]["hp"])
	if not _spend_allies(session, demo.catalog):
		return
	var initial_rng: int = session.checkpoint()["rng"]
	var opening := session.next_enemy_intent()
	if not _check(opening != null, "The boss has a legal opener"):
		return
	assert_true(session.checkpoint()["units"][BOSS]["energy"] < demo.catalog.skill("flurry").energy_cost)
	assert_eq(opening.skill, demo.catalog.unit("boss").skill_id("skill_1"), "Attacks drained the boss below the price of its preferred slot")
	assert_true(opening.selected_target in BattleFormation.living(session.checkpoint(), "ally"))
	var resolved := session.submit(opening)
	if _check(resolved.error.is_empty(), "Settle the bound opener"):
		assert_ne(resolved.state["rng"], initial_rng, "A settled regular choice commits its target draw")
		var resumed := _complete(session)
		assert_eq(resumed.error, "")


func test_enemy_preview_and_rejection_preserve_rng_when_a_seat_is_defeated() -> void:
	var input := _prepare()
	if input == null:
		return
	var initial := input.initial.duplicate(true)
	initial["units"][STRIKER]["hp"] = 0
	var session := BattleSession.new(initial, input.catalog)
	if not _check(session.begin().error.is_empty(), "Begin with a defeated ally") or not _spend_allies(session, input.catalog):
		return
	var before := session.checkpoint()
	var predicted_rng := RandomNumberGenerator.new()
	predicted_rng.state = before["rng"]
	var legal_targets := BattleFormation.living(before, "ally")
	var expected_target: String = legal_targets[predicted_rng.randi_range(0, legal_targets.size() - 1)]
	var opening := session.next_enemy_intent()
	if not _check(opening != null, "The ordinary AI chooses among live targets"):
		return
	assert_true(before["units"][BOSS]["energy"] < input.catalog.skill("flurry").energy_cost)
	assert_eq(opening.skill, input.catalog.unit("boss").skill_id("skill_1"))
	assert_eq(opening.selected_target, expected_target)
	assert_eq(session.next_enemy_intent().to_dictionary(), opening.to_dictionary())
	assert_eq(session.checkpoint(), before, "Repeated read-only previews do not commit RNG")
	var alternate: String = legal_targets.filter(func(id): return id != expected_target)[0]
	var wrong := BattleIntent.action(session.current_opportunity(), BOSS, opening.skill, alternate, "enemy_ai")
	var rejected := session.submit(wrong)
	assert_false(rejected.error.is_empty(), "Another legal target still disagrees with the enemy's seeded decision")
	assert_eq(session.checkpoint(), before, "Rejected selection preserves the committed state and RNG")
	var accepted := session.submit(opening)
	if _check(accepted.error.is_empty(), "Settle the seeded fallback"):
		assert_eq(accepted.state["rng"], predicted_rng.state)
		assert_eq(_records(accepted, "enemy_intent_selected")[0]["details"]["target_reason"], "seeded_target")


func test_reserved_ultimate_after_two_hits_keeps_buff_until_regular_finish() -> void:
	var input := _prepare(REGULAR)
	if input == null:
		return
	var owner := input.catalog.unit("striker")
	var two_hit := Fixture.damage_skill("test_two_hits_before_ultimate", 2, 1)
	two_hit.skill_type = "skill_2"
	Fixture.equip(input.catalog, owner, two_hit)
	var ultimate := Fixture.damage_skill("test_ultimate_before_finish", 1, 0)
	ultimate.effects[0].arguments["power_percent"] = 25
	ultimate.charge_cost = BattleResourceScale.MAX_CHARGE
	ultimate.skill_type = "ultimate"

	Fixture.equip(input.catalog, owner, ultimate)
	var buff := BattlePowerDefinition.new()
	buff.id = "test_buff_until_regular_finish"
	buff.display_name = buff.id
	buff.duration_clock = "turn_finish"
	buff.duration = 1
	buff.values = {Ctx_ReadAttributes.ATTACK_BONUS: 10}
	Fixture.give_power(input.catalog, owner, buff)
	var session := _open(input, {STRIKER: {"charge": BattleResourceScale.MAX_CHARGE}})
	if session == null:
		return
	var original_window := session.current_opportunity()
	var regular_id: String = original_window.turn_ids[STRIKER]
	var settled := session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, two_hit.id, BOSS))
	if not _check(settled.error.is_empty() and settled.window.kind == "playback", settled.error):
		return
	assert_eq(_records(settled, "damage_finished").size(), 2)
	assert_eq(settled.state["turns"][STRIKER]["status"], BattleTurnState.FINISH)
	assert_true(_records(settled, "turn_ended").is_empty())
	assert_false(Fixture.starting_power(settled.state["units"][STRIKER], buff.id).is_empty())
	var playback := settled.window.playback_id
	var command := BattleIntent.ultimate(settled.window, STRIKER, ultimate.id, BOSS)
	var reserved := session.submit(command)
	if not _check(reserved.error.is_empty() and reserved.kind == "reservation", reserved.error):
		return
	assert_eq(reserved.window.playback_id, playback)
	assert_eq(reserved.state["step"], int(settled.state["step"]) + 1)
	assert_eq(reserved.state["units"][STRIKER]["charge"], BattleResourceScale.MAX_CHARGE)
	assert_true(reserved.facts.is_empty(), "Reservation neither plays nor pays")
	var stale := BattleIntent.action(original_window, GUARD, input.catalog.unit("guard").skill_id("skill_1"), BOSS)
	assert_eq(session.submit(stale).status, "rejected")
	assert_eq(session.submit(command).status, "rejected")
	assert_eq(session.complete_playback(playback + "/wrong").status, "rejected")
	assert_eq(session.checkpoint(), reserved.state)
	var inserted := _complete(session)
	if not _check(inserted.error.is_empty() and inserted.window.kind == "playback", inserted.error):
		return
	var inserted_id := inserted.window.turn_id
	assert_true(inserted_id != regular_id)
	assert_eq(inserted.state["round_id"], settled.state["round_id"])
	assert_eq(inserted.state["turns"][STRIKER]["status"], BattleTurnState.FINISH)
	assert_eq(inserted.state["units"][STRIKER]["charge"], 0)
	assert_eq(session.complete_playback(playback).status, "rejected")
	assert_eq(session.checkpoint(), inserted.state)
	var damage := _records(inserted, "damage_inputs_prepared")
	if _check(damage.size() == 1, "The inserted ultimate enters the shared damage formula once"):
		assert_eq(damage[0]["turn_id"], inserted_id)
		assert_true(damage[0]["details"]["attack_contributions"].any(
			func(contribution): return contribution["power_definition"] == buff.id), "Ultimate reads the unexpired Buff")
	var resumed := _complete(session)
	if not _check(resumed.error.is_empty(), resumed.error):
		return
	var ended := _records(resumed, "turn_ended")
	assert_eq(ended.map(func(row): return row["turn_id"]), [inserted_id, regular_id])
	var durations := _records(resumed, "power_duration")
	if _check(durations.size() == 1, "Only regular Finish ticks the Buff"):
		assert_eq(durations[0]["turn_id"], regular_id)
	assert_true(Fixture.starting_power(resumed.state["units"][STRIKER], buff.id).is_empty())


func test_medic_recharges_a_closed_ally_to_insert_during_her_playback() -> void:
	var input := _prepare(REGULAR)
	if input == null:
		return
	var owner := input.catalog.unit("striker")
	var ordinary := Fixture.damage_skill("test_recharged_ally_ordinary", 1, 1)
	ordinary.skill_type = "skill_2"
	Fixture.equip(input.catalog, owner, ordinary)
	var ultimate := Fixture.damage_skill("test_recharged_ally_ultimate", 1, 1)
	ultimate.charge_cost = BattleResourceScale.MAX_CHARGE
	ultimate.skill_type = "ultimate"

	Fixture.equip(input.catalog, owner, ultimate)
	var session := _open(input, {STRIKER: {"energy": owner.max_energy - owner.energy_unit - 1,
		"charge": BattleResourceScale.MAX_CHARGE - owner.energy_unit - 1}})
	if session == null:
		return
	var attack := session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, ordinary.id, BOSS))
	if not _check(attack.error.is_empty(), attack.error):
		return
	var closed := _complete(session)
	if not _check(closed.error.is_empty(), closed.error):
		return
	assert_eq(closed.state["turns"][STRIKER]["status"], BattleTurnState.CLOSED)
	assert_eq(closed.state["units"][STRIKER]["charge"], BattleResourceScale.MAX_CHARGE - 1)
	var medic_id: String = closed.window.turn_ids[MEDIC]
	var heal_id := input.catalog.unit("medic").skill_id("skill_2")
	assert_eq(heal_id, "medic_heal")
	var healed := session.submit(BattleIntent.action(session.current_opportunity(), MEDIC, heal_id, STRIKER))
	if not _check(healed.error.is_empty() and healed.window.kind == "playback", healed.error):
		return
	assert_eq(healed.state["units"][STRIKER]["energy"], owner.max_energy)
	assert_eq(healed.state["units"][STRIKER]["charge"], BattleResourceScale.MAX_CHARGE)
	assert_eq(healed.player_options.get(STRIKER, {}).keys(), ["ultimate"])
	var reserved := session.submit(BattleIntent.ultimate(healed.window, STRIKER, ultimate.id, BOSS))
	if not _check(reserved.error.is_empty() and reserved.window.playback_id == healed.window.playback_id, reserved.error):
		return
	var inserted := _complete(session)
	if not _check(inserted.error.is_empty() and inserted.window.kind == "playback", inserted.error):
		return
	assert_eq(BattleTurnState.active(inserted.state)["actor"], STRIKER)
	assert_eq(inserted.state["turns"][MEDIC]["status"], BattleTurnState.FINISH)
	assert_eq(inserted.state["turns"][STRIKER], closed.state["turns"][STRIKER])
	var resumed := _complete(session)
	if _check(resumed.error.is_empty(), resumed.error):
		assert_eq(resumed.state["turns"][STRIKER], closed.state["turns"][STRIKER])
		assert_eq(resumed.state["turns"][MEDIC]["status"], BattleTurnState.CLOSED)
		assert_eq(_records(resumed, "turn_ended").map(func(row): return row["turn_id"]),
			[inserted.window.turn_id, medic_id])
	_export_session_case("test_medic_recharges_a_closed_ally_to_insert_during_her_playback", input.catalog,
		[attack, closed, healed, reserved, inserted, resumed])


func test_skill_grants_a_new_regular_turn_to_a_closed_ally_in_the_same_round() -> void:
	var input := _prepare(REGULAR)
	if input == null:
		return
	var striker := input.catalog.unit("striker")
	var attack := Fixture.damage_skill("test_repeat_regular_attack", 1, 1)
	attack.skill_type = "skill_2"
	Fixture.equip(input.catalog, striker, attack)
	var buff := BattlePowerDefinition.new()
	buff.id = "test_two_regular_turns"
	buff.display_name = buff.id
	buff.duration_clock = "turn_finish"
	buff.duration = 2
	Fixture.give_power(input.catalog, striker, buff)
	var grant := BattleSkill.new()
	grant.id = "test_medic_grants_regular_turn"
	grant.display_name = grant.id
	grant.target_rule = BattleSkill.Target.OTHER_ALLY
	grant.effects = [Fixture.operation("request_turn", "action.selected_target", {})]
	grant.skill_type = "skill_2"
	Fixture.equip(input.catalog, input.catalog.unit("medic"), grant)
	var session := _open(input)
	if session == null:
		return
	var first := session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, attack.id, BOSS))
	if not _check(first.error.is_empty() and first.window.kind == "playback", "Settle the first regular skill"):
		return
	var closed := _complete(session)
	if not _check(closed.error.is_empty() and closed.window.kind == "action", "Finish the original regular Turn"):
		return
	assert_eq(closed.state["turns"][STRIKER]["status"], BattleTurnState.CLOSED)
	assert_eq(Fixture.starting_power(closed.state["units"][STRIKER], buff.id)["remaining_duration"], 1)
	var waiting_guard: Dictionary = closed.state["turns"][GUARD]
	var gifted := session.submit(BattleIntent.action(session.current_opportunity(), MEDIC, grant.id, STRIKER))
	if not _check(gifted.error.is_empty() and gifted.window.kind == "playback", "Publish the grant while holding the ordinary window"):
		return
	assert_eq(gifted.window.round_id, first.window.round_id)
	assert_eq(gifted.state["turns"][GUARD], waiting_guard)
	assert_true(_records(gifted, "turn_started").is_empty(), "The granted Turn waits for the skill's playback")
	assert_true(gifted.window.actors.is_empty(), "The grant never opens ordinary input during playback")
	var early := session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, attack.id, BOSS))
	assert_eq(early.status, "rejected")
	var enqueued := _records(gifted, "turn_request_enqueued")
	var scheduled := _records(gifted, "turn_scheduled")
	if _check(enqueued.size() == 1 and scheduled.size() == 1, "Trace one skill request to a scheduled Turn"):
		assert_eq(enqueued[0]["request_id"], scheduled[0]["request_id"])
		assert_eq(scheduled[0]["actor"], STRIKER)
	var ready := _complete(session)
	if not _check(ready.error.is_empty() and ready.window.kind == "action", "Open ordinary input after the grant skill's playback"):
		return
	assert_eq(ready.window.round_id, first.window.round_id)
	assert_eq(ready.state["turns"][GUARD], waiting_guard)
	assert_true(ready.window.actors.has(STRIKER))
	var granted_id: String = ready.window.turn_ids.get(STRIKER, "")
	assert_true(granted_id != first.window.turn_id and not granted_id.is_empty())
	var prepared := _records(ready, "turn_started")
	if _check(prepared.size() == 1, "Prepare only the granted regular Turn"):
		assert_eq(prepared[0]["turn_id"], granted_id)
		assert_eq(prepared[0]["turn_kind"], BattleTurnState.REGULAR)
	assert_eq(Fixture.starting_power(ready.state["units"][STRIKER], buff.id)["remaining_duration"], 1)
	var repeated := session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, attack.id, BOSS))
	if not _check(repeated.error.is_empty() and repeated.window.turn_id == granted_id, "Use the granted regular Turn"):
		return
	var finished := _complete(session)
	if _check(finished.error.is_empty(), finished.error):
		assert_eq(_records(finished, "turn_ended").map(func(row): return row["turn_id"]), [granted_id])
		assert_true(Fixture.starting_power(finished.state["units"][STRIKER], buff.id).is_empty())
		assert_eq(finished.state["turns"][GUARD], waiting_guard)
	_export_session_case("test_skill_grants_a_new_regular_turn_to_a_closed_ally_in_the_same_round", input.catalog,
		[first, closed, gifted, early, ready, repeated, finished])


func test_nested_ultimate_reservations_resume_each_window_in_fifo_order() -> void:
	var input := _prepare(REGULAR)
	if input == null:
		return
	var ordinary := Fixture.damage_skill("test_window_starter", 1, 1)
	ordinary.skill_type = "skill_2"
	Fixture.equip(input.catalog, input.catalog.unit("striker"), ordinary)
	var ultimates := {}
	var full_charge := {}
	for actor: String in [STRIKER, MEDIC, GUARD]:
		var id := actor.trim_prefix("a:")
		var skill := Fixture.damage_skill("test_window_insert_" + id, 1, 1)
		skill.charge_cost = BattleResourceScale.MAX_CHARGE
		skill.skill_type = "ultimate"

		Fixture.equip(input.catalog, input.catalog.unit(id), skill)
		ultimates[actor] = skill.id
		full_charge[actor] = {"charge": BattleResourceScale.MAX_CHARGE}
	var session := _open(input, full_charge)
	if session == null:
		return
	var regular_id: String = session.current_opportunity().turn_ids[STRIKER]
	var ordinary_update := session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, ordinary.id, BOSS))
	if not _check(ordinary_update.error.is_empty(), ordinary_update.error):
		return
	var updates: Array[BattleUpdate] = [ordinary_update]
	var request_ids := {}
	for actor: String in [STRIKER, MEDIC]:
		var reserved := session.submit(BattleIntent.ultimate(ordinary_update.window, actor, ultimates[actor], BOSS))
		if not _check(reserved.error.is_empty(), reserved.error):
			return
		updates.append(reserved)
		request_ids[actor] = _records(reserved, "ultimate_reserved")[0]["request_id"]
	var first := _complete(session)
	if not _check(first.error.is_empty() and first.window.kind == "playback", first.error):
		return
	assert_eq(BattleTurnState.active(first.state)["actor"], STRIKER)
	assert_eq(_records(first, "action_started")[0]["request_id"], request_ids[STRIKER])
	assert_true(first.player_options[MEDIC]["ultimate"]["targets"].is_empty(), "A sibling pending in the ancestor window cannot rebook")
	var duplicate := BattleIntent.ultimate(first.window, MEDIC, ultimates[MEDIC], BOSS)
	var declined := session.submit(duplicate)
	assert_eq(declined.status, "rejected")
	var nested := session.submit(BattleIntent.ultimate(first.window, GUARD, ultimates[GUARD], BOSS))
	if not _check(nested.error.is_empty(), nested.error):
		return
	assert_eq(nested.window.playback_id, first.window.playback_id)
	var child := _complete(session)
	if not _check(child.error.is_empty() and child.window.kind == "playback", child.error):
		return
	assert_eq(BattleTurnState.active(child.state)["actor"], GUARD)
	assert_true(_records(child, "turn_ended").is_empty(), "The parent still waits in Finish")
	var expired := session.complete_playback(first.window.playback_id)
	assert_eq(expired.status, "rejected")
	assert_eq(session.checkpoint(), child.state)
	# A restored parent must close the Turn it captured, even when another Turn is on top.
	var mismatched := session.checkpoint()
	mismatched["playback_continuations"].back()["finish_turn_id"] = child.window.turn_id
	var restored := BattleSession.new(mismatched, input.catalog)
	var rejected := _complete(restored)
	assert_eq(rejected.status, "rolled_back")
	assert_eq(restored.checkpoint(), mismatched)
	var sibling := _complete(session)
	if not _check(sibling.error.is_empty() and sibling.window.kind == "playback", sibling.error):
		return
	assert_eq(BattleTurnState.active(sibling.state)["actor"], MEDIC)
	assert_eq(_records(sibling, "action_started")[0]["request_id"], request_ids[MEDIC])
	assert_eq(_records(sibling, "turn_ended").map(func(row): return row["turn_id"]),
		[child.window.turn_id, first.window.turn_id])
	var resumed := _complete(session)
	if _check(resumed.error.is_empty(), resumed.error):
		assert_eq(_records(resumed, "turn_ended").map(func(row): return row["turn_id"]),
			[sibling.window.turn_id, regular_id])
		assert_eq(resumed.state["turns"][STRIKER]["status"], BattleTurnState.CLOSED)
		assert_true(resumed.state["insert_turns"].is_empty())
		updates.append_array([first, declined, nested, child, expired, sibling, resumed])
		_export_session_case("nested_ultimate_reservations", input.catalog, updates)


func test_queued_ultimate_rechecks_after_inserted_turn_start_removes_target() -> void:
	var input := _prepare(REGULAR)
	if input == null:
		return
	var opener := Fixture.damage_skill("test_recheck_opener", 1, 1)
	opener.skill_type = "skill_2"
	Fixture.equip(input.catalog, input.catalog.unit("striker"), opener)
	var ultimate := Fixture.damage_skill("test_recheck_ultimate", 1, 1)
	ultimate.skill_type = "ultimate"
	ultimate.charge_cost = BattleResourceScale.MAX_CHARGE
	Fixture.equip(input.catalog, input.catalog.unit("medic"), ultimate)
	var response := Fixture.reaction("test_remove_reserved_target", "turn_started", "field",
		[{"left": "event.turn_kind", "compare": "eq", "right": BattleTurnState.INSERTED}],
		[Fixture.operation("request_damage", "power.holder", {"power_percent": 10000})])
	Fixture.give_reaction(input.catalog, input.catalog.unit("boss"), response)
	var session := _open(input, {MEDIC: {"charge": ultimate.charge_cost}, BOSS: {"hp": 1}})
	if session == null:
		return
	var opened := session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, opener.id, "e:left"))
	if not _check(opened.error.is_empty(), opened.error):
		return
	var reserved := session.submit(BattleIntent.ultimate(opened.window, MEDIC, ultimate.id, BOSS))
	if not _check(reserved.error.is_empty(), reserved.error):
		return
	var resolved := _complete(session)
	if not _check(resolved.error.is_empty(), resolved.error):
		return
	var entered := _records(resolved, "ultimate_inserted")
	var declined := _records(resolved, "ultimate_rejected")
	var returned := _records(resolved, "ultimate_resumed")
	if not _check(entered.size() == 1 and declined.size() == 1 and returned.size() == 1, "Admit at dequeue, decline after Turn entry, resume the parent"):
		return
	assert_eq(declined[0].details.reason, "target_ineligible")
	assert_true(declined[0].details.after_prepare)
	assert_eq(declined[0].request_id, _records(reserved, "ultimate_reserved")[0].request_id)
	assert_true(entered[0].sequence < declined[0].sequence and declined[0].sequence < returned[0].sequence)
	assert_eq(returned[0].details.inserted_turn_id, entered[0].turn_id)
	assert_eq(resolved.state.units[BOSS].hp, 0)
	assert_eq(resolved.state.units[MEDIC].charge, ultimate.charge_cost)
	assert_true(resolved.state.insert_turns.is_empty())
	assert_true(_records(resolved, "action_started").is_empty())
	_export_session_case("post_open_ultimate_recheck", input.catalog, [opened, reserved, resolved])


func test_turn_request_receipt_and_progression_rejection_refer_to_the_same_request() -> void:
	var input := _prepare(REGULAR)
	if input == null:
		return
	var grant := BattleSkill.new()
	grant.id = "offer_extra_turn"
	grant.display_name = grant.id
	grant.effects = [Fixture.operation("request_turn", "action.selected_target", {})]
	grant.skill_type = "skill_2"
	Fixture.equip(input.catalog, input.catalog.unit("medic"), grant)
	var session := _open(input)
	if session == null:
		return
	var update := session.submit(BattleIntent.action(session.current_opportunity(), MEDIC, grant.id, BOSS))
	var requests := _records(update, "turn_request_enqueued")
	var rejected := _records(update, "turn_request_rejected")
	if _check(requests.size() == 1 and rejected.size() == 1, "The progression boundary decides an opposing turn request"):
		assert_eq(requests[0]["request_id"], rejected[0]["request_id"])
		assert_eq(rejected[0]["details"]["reason"], "outside_active_side")
		assert_eq(_records(update, "turn_scheduled").size(), 0)
		assert_eq(update.window.kind, "playback")


func test_failed_reserved_ultimate_rolls_back_the_entire_completion_and_can_retry() -> void:
	var input := _prepare(REGULAR)
	if input == null:
		return
	var owner := input.catalog.unit("striker")
	var failing := Fixture.damage_skill("test_failing_insert", 1, 1)
	failing.charge_cost = BattleResourceScale.MAX_CHARGE
	failing.skill_type = "ultimate"

	Fixture.equip(input.catalog, owner, failing)
	var looping := Fixture.damage_skill("test_failing_insert_loop", 1, 0)
	_give_request_rule(input.catalog, owner, "test_failed_insert_loop", "source", [], "event.selected_target", looping)
	var successful := Fixture.damage_skill("test_later_insert", 1, 1)
	successful.charge_cost = BattleResourceScale.MAX_CHARGE
	successful.skill_type = "ultimate"

	Fixture.equip(input.catalog, input.catalog.unit("medic"), successful)
	var full_charge := {STRIKER: {"charge": BattleResourceScale.MAX_CHARGE}, MEDIC: {"charge": BattleResourceScale.MAX_CHARGE}}
	var session := _open(input, full_charge)
	if session == null:
		return
	var before := session.checkpoint()
	var immediate := BattleIntent.ultimate(session.current_opportunity(), STRIKER, failing.id, BOSS)
	var rolled_back := session.submit(immediate)
	assert_eq(rolled_back.status, "rolled_back")
	assert_true(rolled_back.facts.is_empty())
	assert_eq(session.checkpoint(), before)
	var settled := session.submit(BattleIntent.action(session.current_opportunity(), MEDIC, input.catalog.unit("medic").skill_id("skill_1"), BOSS))
	if not _check(settled.error.is_empty(), settled.error):
		return
	var regular_id := settled.window.turn_id
	var first := session.submit(BattleIntent.ultimate(settled.window, STRIKER, failing.id, BOSS))
	var second := session.submit(BattleIntent.ultimate(settled.window, MEDIC, successful.id, BOSS))
	if not _check(first.error.is_empty() and second.error.is_empty(), "Reserve both ultimates in one playback"):
		return
	var booked := session.checkpoint()
	var failed := _complete(session)
	if not _check(failed.status == "rolled_back" and not failed.error.is_empty(), "Abort a failed completion as one candidate"):
		return
	assert_eq(session.checkpoint(), booked, "Keep the FIFO, resources, RNG and pending regular Finish exactly as committed")
	assert_true(failed.facts.is_empty())
	assert_eq(_records(failed, "resolution_limit").size(), 1)
	var transcript := BattleRecordTimeline.new()
	transcript.record_step({"type": "complete_playback"}, failed.to_dictionary())
	assert_eq(transcript.items.size(), 1, "A rollback stays one failed attempt in history")
	assert_eq(transcript.items[0].status, "rolled_back")
	assert_false(transcript.items[0].rows.any(func(row): return row.has("fact_sequence") or row.has("trigger_fact_sequence")),
		"Candidate events cannot be presented as committed facts")
	# Repair the deliberately cyclic authored rule, then replay the same completion.
	var rule := input.catalog.power("test_failed_insert_loop_power").reactions[0]
	rule.conditions = [{"left": "event.skill", "compare": "eq", "right": failing.id}]
	var resumed := _complete(session)
	if not _check(resumed.error.is_empty(), resumed.error):
		return
	assert_eq(BattleTurnState.active(resumed.state)["actor"], STRIKER)
	var next := _complete(session)
	if not _check(next.error.is_empty(), next.error):
		return
	assert_eq(BattleTurnState.active(next.state)["actor"], MEDIC)
	var finished := _complete(session)
	if _check(finished.error.is_empty(), finished.error):
		assert_eq(_records(finished, "turn_ended").map(func(row): return row["turn_id"]),
			[next.window.turn_id, regular_id])


func test_room_retries_the_pending_receipt_after_a_reserved_ultimate_rolls_back() -> void:
	var entry := _prepare(REGULAR)
	if entry == null:
		return
	var striker := entry.catalog.unit("striker")
	var ultimate := Fixture.damage_skill("test_receipt_ultimate", 1, 1)
	ultimate.skill_type = "ultimate"
	ultimate.charge_cost = BattleResourceScale.MAX_CHARGE
	Fixture.equip(entry.catalog, striker, ultimate)
	var looping := Fixture.damage_skill("test_receipt_loop", 1, 0)
	_give_request_rule(entry.catalog, striker, "test_receipt", "source", [], "event.selected_target", looping)
	var built := BattleBuildInitialState.build(entry.party, "room_retry", entry.catalog)
	if not _check(built.error.is_empty(), built.error):
		return
	entry.initial = built.state
	entry.initial["units"][STRIKER]["charge"] = BattleResourceScale.MAX_CHARGE
	var room := preload("res://30_BattleRoom/BattleRoom.tscn").instantiate() as BattleRoom
	register_cleanup(func(): room.free())
	room.observer_window_enabled = false
	if not _check(room.prepare_entry(entry, func(_result): return "", "res://20_World/40_Map/Map.tscn").is_empty(), "Prepare real room"):
		return
	var receipts: Array[Dictionary] = []
	room.command_resolved.connect(func(command: Dictionary, result: Dictionary):
		if command["type"] == "complete_playback":
			receipts.append({"id": command["playback_id"], "status": result["status"]}))
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(room)
	await tree.process_frame
	await tree.process_frame
	var session: BattleSession = room.get("_session")
	var medic_skill := entry.catalog.unit("medic").skill_id("skill_1")
	room._intent_requested(BattleIntent.action(session.current_opportunity(), MEDIC, medic_skill, BOSS), "")
	var parent := session.current_opportunity()
	room._intent_requested(BattleIntent.ultimate(parent, STRIKER, ultimate.id, BOSS), "")
	var booked := session.checkpoint()
	var view := room.get_node("BattleView") as BattleView
	var button := view.get_node("%SkipPlayback") as Button
	button.pressed.emit()
	assert_eq(session.checkpoint(), booked)
	assert_eq(receipts, [{"id": parent.playback_id, "status": "rolled_back"}])
	assert_eq(button.text, "重试回合推进")
	view.playback_finished.emit(parent.playback_id)
	assert_eq(receipts.size(), 1, "A repeated visual completion cannot retry the command")
	var rule := entry.catalog.power("test_receipt_power").reactions[0]
	rule.conditions = [{"left": "event.skill", "compare": "eq", "right": ultimate.id}]
	button.pressed.emit()
	assert_eq(receipts.size(), 2)
	if receipts.size() == 2:
		assert_eq(receipts[1], {"id": parent.playback_id, "status": "committed"})
	assert_ne(session.current_opportunity().playback_id, parent.playback_id)
	assert_eq(BattleTurnState.active(session.checkpoint()).actor, STRIKER)
	view.playback_finished.emit(parent.playback_id)
	assert_eq(receipts.size(), 2, "The old receipt cannot acknowledge the child window")


func test_player_can_reserve_an_ultimate_during_enemy_playback_and_resume_that_turn() -> void:
	var entry := _prepare(REGULAR)
	if entry == null:
		return
	var session := _open(entry, {MEDIC: {"charge": BattleResourceScale.MAX_CHARGE}})
	if session == null or not _spend_allies(session, entry.catalog):
		return
	var enemy := session.next_enemy_intent()
	if not _check(enemy != null, "Reach the enemy's regular action"):
		return
	var attack := session.submit(enemy)
	if not _check(attack.error.is_empty() and attack.window.kind == "playback", attack.error):
		return
	var ultimate := entry.catalog.unit("medic").equipped_skill("ultimate")
	assert_eq(attack.window.side, "enemy")
	assert_true(STRIKER in attack.player_options[MEDIC].ultimate.targets)
	var before_reservation := session.checkpoint()
	var wrong_source := BattleIntent.ultimate(attack.window, MEDIC, ultimate.id, STRIKER, "enemy_ai")
	assert_false(session.submit(wrong_source).error.is_empty())
	assert_eq(session.checkpoint(), before_reservation)
	var reserved := session.submit(BattleIntent.ultimate(attack.window, MEDIC, ultimate.id, STRIKER))
	if not _check(reserved.error.is_empty(), reserved.error):
		return
	assert_eq(reserved.state.units[MEDIC].charge, BattleResourceScale.MAX_CHARGE)
	var cast := _complete(session)
	if not _check(cast.error.is_empty() and cast.window.kind == "playback", cast.error):
		return
	assert_eq(cast.window.round_id, attack.window.round_id)
	assert_eq(BattleTurnState.active(cast.state).actor, MEDIC)
	assert_eq(BattleTurnState.active(cast.state).kind, BattleTurnState.INSERTED)
	assert_eq(cast.state.units[MEDIC].charge, 0)
	var returned := _complete(session)
	if not _check(returned.error.is_empty(), returned.error):
		return
	var resume := _records(returned, "ultimate_resumed")
	assert_eq(resume.map(func(row): return row.details.resume_turn_id), [enemy.turn_id])
	assert_eq(returned.state.turns[enemy.actor].status, BattleTurnState.CLOSED)


func test_two_decision_sources_can_answer_one_window() -> void:
	var input := _prepare()
	if input == null:
		return
	var skill := Fixture.damage_skill("test_paid_shot", 1, 1)
	skill.energy_cost = 3
	skill.skill_type = "skill_2"
	Fixture.equip(input.catalog, input.catalog.unit("striker"), skill)
	var player := _open(input)
	var automated := _open(input)
	if player == null or automated == null:
		return
	var window := player.current_opportunity()
	var before := player.checkpoint()
	var stale := BattleIntent.action(window, STRIKER, skill.id, BOSS)
	stale.turn_id += "/obsolete"
	assert_true(not player.submit(stale).error.is_empty(), "Step alone does not authorize a different turn")
	assert_eq(player.checkpoint(), before)
	var po := BattleIntent.action(window, STRIKER, skill.id, BOSS)
	po.command_id = "test/player"
	var ai := BattleIntent.action(automated.current_opportunity(), STRIKER, skill.id, BOSS, "ally_ai")
	ai.command_id = "test/automation"
	var player_update := player.submit(po)
	var automatic_update := automated.submit(ai)
	if not _check(player_update.error.is_empty() and automatic_update.error.is_empty(), "Either decision source can submit"):
		return
	assert_eq(player_update.previous, before)
	assert_eq(automatic_update.state, player_update.state, "Decision source never changes settlement")
	assert_eq(player_update.state["step"], int(before["step"]) + 1)
	assert_eq(player.checkpoint(), player_update.state)
	if _check(player_update.window != null and automatic_update.window != null, "Publish the next window with the committed table"):
		assert_eq(player_update.window.step, player_update.state["step"], "Stamp the window with the committed step")
		assert_eq(player_update.window.to_dictionary(), player.current_opportunity().to_dictionary())
		assert_eq(automatic_update.window.to_dictionary(), player_update.window.to_dictionary())
		var exported := player_update.to_dictionary()
		assert_eq(exported["window"], player_update.window.to_dictionary())
		assert_eq(exported["player_options"], player_update.player_options)
		assert_eq(player_update.player_options, automatic_update.player_options)
		assert_eq(player_update.window.kind, "playback")
		assert_false(player_update.player_options.get(STRIKER, {}).has("skill_1"), "Playback publishes only ultimate options")
	var resumed := _complete(player)
	if _check(resumed.error.is_empty() and resumed.window.kind == "action", "Playback completes into an ordinary choice"):
		assert_false(STRIKER in resumed.window.actors, "A closed personal turn offers no ordinary choice")
		var exported := resumed.to_dictionary()
		exported["player_options"][GUARD]["skill_1"]["targets"].clear()
		assert_false(resumed.player_options[GUARD]["skill_1"]["targets"].is_empty(), "Exported options are detached")
	assert_false(player.submit(po).error.is_empty(), "The previous window cannot be reused after the new options are published")
	assert_eq(_records(player_update, "candidate_ready").size(), 1)
	assert_eq(_records(automatic_update, "candidate_opened")[0]["details"]["intent"]["decision_source"], "ally_ai")
	assert_true(player_update.trace.all(func(record): return record["command_id"] == po.command_id))
	assert_true(player_update.facts.all(func(fact): return fact["command_id"] == po.command_id))
	var checked := _records(player_update, "action_checked")
	var started := _records(player_update, "action_started")
	if _check(checked.size() == 1 and started.size() == 1, "Trace one validation and start"):
		assert_true(checked[0]["sequence"] < started[0]["sequence"])
		assert_eq(started[0]["details"]["before"]["energy"], before["units"][STRIKER]["energy"])
		assert_eq(started[0]["details"]["after"]["energy"], int(before["units"][STRIKER]["energy"]) - 3)
		assert_eq(player_update.state["turns"][STRIKER]["status"], BattleTurnState.FINISH)
	player_update.state["units"][STRIKER]["energy"] = 0
	assert_eq(player.checkpoint()["units"][STRIKER]["energy"], resumed.state["units"][STRIKER]["energy"],
		"Mutating an earlier publish cannot change the session after the recovery at Finish")


func test_late_failed_chains_discard_turn_payment_and_rng() -> void:
	for side in ["ally", "enemy"]:
		var input := _prepare()
		if input == null:
			return
		var actor := STRIKER if side == "ally" else BOSS
		var owner := input.catalog.unit(actor.trim_prefix("a:").trim_prefix("e:"))
		var looping := Fixture.damage_skill("test_chain_repeat", 1, 0)
		var paid := Fixture.damage_skill("test_chain_start", 1, 0)
		paid.energy_cost = 2
		paid.skill_type = "skill_2"
		Fixture.equip(input.catalog, owner, paid)
		_give_request_rule(input.catalog, owner, "test_loop_start", "source",
			[{"left": "event.skill", "compare": "eq", "right": paid.id}], "event.selected_target", looping)
		_give_request_rule(input.catalog, owner, "test_loop_repeat", "source",
			[{"left": "event.skill", "compare": "eq", "right": looping.id}], "event.selected_target", looping)
		var session := _open(input)
		if session == null:
			return
		if side == "enemy" and not _spend_allies(session, input.catalog):
			return
		var before := session.checkpoint()
		var intent := BattleIntent.action(session.current_opportunity(), actor, paid.id, BOSS) if side == "ally" else session.next_enemy_intent()
		if not _check(intent != null and intent.skill == paid.id, "Preview the first paid shot"):
			return
		var rejected := session.submit(intent)
		assert_true("超出结算上限" in rejected.error, "Reject a failure reached after effects ran")
		assert_eq(rejected.status, "rolled_back")
		assert_true(rejected.state.is_empty() and rejected.facts.is_empty(), "Reject without a publication")
		assert_true(rejected.window == null, "A rejected candidate never publishes a window")
		assert_true(rejected.player_options.is_empty(), "A rejected candidate never publishes options")
		assert_eq(_records(rejected, "resolution_limit").size(), 1)
		assert_true(_records(rejected, "candidate_ready").is_empty())
		assert_eq(session.checkpoint(), before, "Keep the whole published table after a failed %s chain" % side)
		var started := _records(rejected, "action_started")
		if _check(not started.is_empty(), "The failed candidate did begin settlement and pay"):
			assert_eq(started[0]["details"]["after"]["energy"], int(before["units"][actor]["energy"]) - 2)
		if side == "ally":
			var safe_choice := BattleIntent.action(session.current_opportunity(), actor, owner.skill_id("skill_1"), BOSS)
			safe_choice.command_id = "safe_alternative"
			var alternative := session.submit(safe_choice)
			if _check(alternative.error.is_empty(), alternative.error):
				assert_true(rejected.attempt_id != alternative.attempt_id, "A same-step retry receives a new attempt identity")
				assert_true(alternative.trace.all(func(row): return row["attempt_id"] == alternative.attempt_id))
				assert_eq(alternative.state["step"], int(before["step"]) + 1)
				var clean := _open(input)
				assert_eq(clean.checkpoint(), before)
				var clean_result := clean.submit(safe_choice)
				assert_eq(clean_result.error, "")
				assert_eq(alternative.state, clean_result.state)
				assert_eq(alternative.player_options, clean_result.player_options)
				assert_eq(alternative.window.to_dictionary(), clean_result.window.to_dictionary())
				assert_eq(JSON.stringify(alternative.facts).replace(alternative.attempt_id, "<attempt>"),
					JSON.stringify(clean_result.facts).replace(clean_result.attempt_id, "<attempt>"))
		else:
			var selected := _records(rejected, "enemy_intent_selected")
			if _check(selected.size() == 1, "Capture proposed RNG for the rejected enemy choice"):
				assert_true(selected[0]["details"]["rng_after"] != before["rng"], "The candidate had a different RNG")
			assert_eq(session.next_enemy_intent().to_dictionary(), intent.to_dictionary())


func test_progression_skips_a_living_enemy_without_a_legal_action() -> void:
	var input := _prepare(REGULAR)
	if input == null:
		return
	var left := input.catalog.unit("left")
	var limited := Fixture.damage_skill("test_spend_all_energy", 1, 0)
	limited.energy_cost = left.max_energy
	Fixture.equip(input.catalog, left, limited)
	left.enemy_policy = BattleEnemyPolicy.new()
	left.enemy_policy.regular_energy_budget = limited.energy_cost
	_give_request_rule(input.catalog, left, "test_preemptive_action", "field",
		[{"left": "event.source", "compare": "eq", "right": BOSS}], "event.selected_target", limited)
	var session := _open(input)
	if session == null or not _spend_allies(session, input.catalog):
		return
	var before := session.checkpoint()
	assert_true(int(before["units"]["e:left"]["hp"]) > 0)
	assert_eq(before["units"]["e:left"]["energy"], left.max_energy, "The next enemy can pay before the boss")
	var update := session.submit(session.next_enemy_intent())
	if not _check(update.error.is_empty(), "Settle the boss action and its derived action"):
		return
	assert_eq(update.state["units"]["e:left"]["energy"], 0, "A derived action spends the next enemy's energy")
	assert_eq(_records(update, "action_started").size(), 2)
	var resumed := _complete(session)
	if not _check(resumed.error.is_empty(), resumed.error):
		return
	var skipped := _records(resumed, "enemy_skipped")
	if _check(skipped.size() == 1, "Progression records one skipped slot"):
		assert_eq(skipped[0]["details"]["actor"], "e:left")
		assert_eq(skipped[0]["details"]["reason"], "no_legal_action")
	var next := session.next_enemy_intent()
	assert_true(next != null and next.actor == "e:right", "Decision receives the next eligible opportunity")


func test_request_budget_restarts_after_playback() -> void:
	var input := _prepare(REGULAR)
	if input == null:
		return
	var guard := input.catalog.unit("guard")
	var primary := Fixture.damage_skill("test_two_handoffs_primary", 1, 0)
	primary.energy_cost = 2
	primary.skill_type = "skill_2"
	Fixture.equip(input.catalog, guard, primary)
	var invalid := Fixture.damage_skill("test_two_handoffs_invalid", 1, 0)
	var invalid_operations: Array[BattleOperationSpec] = []
	for index in 127:
		invalid_operations.append(Fixture.operation("request_action", "event.source", {}, invalid))
	var burst := BattleEventReaction.new()
	burst.id = "test_first_handoff_requests"
	burst.display_name = burst.id
	burst.event = "action_finished"
	burst.scope = "source"
	burst.conditions = [{"left": "event.skill", "compare": "eq", "right": primary.id}]
	burst.operations = invalid_operations
	Fixture.give_reaction(input.catalog, guard, burst)
	var turn := BattleEventReaction.new()
	turn.id = "test_second_handoff_damage"
	turn.display_name = turn.id
	turn.event = "round_started"
	turn.scope = "field"
	turn.conditions = [{"left": "event.side", "compare": "eq", "right": "enemy"}]
	turn.operations = [Fixture.operation("request_damage", "power.holder", {"power_percent": 17})]
	Fixture.give_reaction(input.catalog, guard, turn)
	var response := BattleEventReaction.new()
	response.id = "test_second_handoff_requests"
	response.display_name = response.id
	response.event = "health_lost"
	response.scope = "target"
	response.conditions = [{"left": "event.confirms_hit", "compare": "eq", "right": false}]
	response.operations = [Fixture.operation("request_action", "event.source", {}, invalid),
			Fixture.operation("request_action", "event.source", {}, invalid)]
	Fixture.give_reaction(input.catalog, guard, response)
	var session := _open(input)
	if session == null:
		return
	var units: Dictionary = session.checkpoint()["units"]
	for actor: String in session.current_opportunity().actors:
		if actor == GUARD:
			continue
		var skill_id := input.catalog.unit(units[actor]["definition"]).skill_id("skill_1")
		var accepted := session.submit(BattleIntent.action(session.current_opportunity(), actor, skill_id, BOSS))
		if not _check(accepted.error.is_empty(), "Spend the other allies' normal opportunities"):
			return
		if not _check(_complete(session).error.is_empty(), "Complete each ally skill playback"):
			return
	assert_eq(session.current_opportunity().actors, [GUARD])
	var settled := session.submit(BattleIntent.action(session.current_opportunity(), GUARD, primary.id, BOSS))
	if not _check(settled.error.is_empty() and settled.window.kind == "playback", settled.error):
		return
	var queued := _records(settled, "action_request_enqueued")
	var checked := _records(settled, "request_checked")
	assert_eq(queued.size(), 127)
	assert_eq(_records(settled, "action_request_taken").size(), 127)
	assert_eq(checked.size(), 127)
	assert_true(checked.all(func(row): return not row["details"]["accepted"]))
	assert_true(_records(settled, "turn_damage_batch_taken").is_empty())
	var resumed := _complete(session)
	if not _check(resumed.error.is_empty() and resumed.window.side == "enemy", resumed.error):
		return
	assert_true(settled.attempt_id != resumed.attempt_id)
	assert_eq(_records(resumed, "turn_damage_batch_taken").size(), 1)
	assert_eq(_records(resumed, "request_checked").size(), 2, "The handoff starts with its own request budget")
	var all_ids := {}
	for row in queued + _records(resumed, "action_request_enqueued"):
		all_ids[row["details"]["request_id"]] = true
	assert_eq(all_ids.size(), 129, "Repeated operations across two attempts retain distinct request identities")


func _prepare(encounter_path: String = ENCOUNTER) -> BattleEntry:
	var defaults := load(DEFAULTS) as NewGameDefaults
	var paths := defaults.party.map(func(character: CharacterDefinition): return character.resource_path)
	var prepared := BattlePrepareRoom.prepare("session_contract", encounter_path, {"party": paths})
	var error: String = prepared["error"]
	return prepared["entry"] if _check(error.is_empty(), error) else null


func _open(input: BattleEntry, unit_overrides: Dictionary = {}) -> BattleSession:
	var prepared := BattleBuildInitialState.build(input.party, "session_contract", input.catalog, input.modifiers)
	var error: String = prepared["error"]
	if not _check(error.is_empty(), error):
		return null
	var state: Dictionary = prepared["state"]
	for actor: String in unit_overrides:
		state["units"][actor].merge(unit_overrides[actor], true)
	var session := BattleSession.new(state, input.catalog)
	var update := session.begin()
	return session if _check(update.error.is_empty(), update.error) else null


func _spend_allies(session: BattleSession, catalog: BattleCatalog) -> bool:
	var units: Dictionary = session.checkpoint()["units"]
	for actor: String in session.current_opportunity().actors:
		var skill_id := catalog.unit(units[actor]["definition"]).skill_id("skill_1")
		var result := session.submit(BattleIntent.action(session.current_opportunity(), actor, skill_id, BOSS))
		if not _check(result.error.is_empty(), result.error):
			return false
		var resumed := _complete(session)
		if not _check(resumed.error.is_empty(), resumed.error):
			return false
	return _check(session.current_opportunity().side == "enemy", "Reach enemy choice through normal input")


func _complete(session: BattleSession) -> BattleUpdate:
	return session.complete_playback(session.current_opportunity().playback_id)


func _export_session_case(test_name: String, catalog: BattleCatalog, updates: Array[BattleUpdate]) -> void:
	var path := OS.get_environment(BattleTraceExport.OUTPUT_ENV)
	if path.is_empty():
		return
	var configuration := BattleCatalogReport.describe(catalog).merged({"verification_layer": "flat_gut_session",
		"test_source": get_script().resource_path, "party_defaults": DEFAULTS})
	var report := BattleTraceExport.new(test_name, configuration)
	for update: BattleUpdate in updates:
		report.record_step(_records(update, "candidate_opened")[0]["details"]["intent"], update.to_dictionary())
	assert_eq(report.write(path), OK)


func _give_request_rule(catalog: BattleCatalog, owner: BattleUnitDefinition, id: String, scope: String,
		conditions: Array[Dictionary], target: String, skill: BattleSkill) -> void:
	var rule := BattleEventReaction.new()
	rule.id = id
	rule.display_name = id
	rule.event = "action_finished"
	rule.scope = scope
	rule.conditions = conditions
	rule.operations = [Fixture.operation("request_action", target, {}, skill)]
	Fixture.give_reaction(catalog, owner, rule)


func _records(update: BattleUpdate, kind: String) -> Array[Dictionary]:
	return update.trace.filter(func(record): return record["kind"] == kind)


func _check(passed: bool, description: String) -> bool:
	assert_true(passed, description)
	return passed
