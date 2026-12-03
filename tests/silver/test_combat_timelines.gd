extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 10] Verify damage targeting, operation sources and Power effects on the live timelines
## @GenChain: [Normal battle input and in-memory authored variants] -> (submit skills and complete their playback through BattleSession) -> [Ordered state and trace assertions]
## @GenUnit: Return: Flat GUT assertions for power, DOT, request handoff and two-panel ObserverWindow
## @Invariant: Authority: Distinct action, damage and turn observations | LegalPath: Prepare production content and extend only the room-local catalog | Never: Write World saves or mutate shared resources
## @TestTier: silver
## @TestBasis: BattleRoom 解析器重写方案.md

const ObserverProbe := preload("res://tests/support/observer_transcript_probe.gd")
const Fixture := preload("res://tests/support/battle_test_content.gd")
const BattleTraceExport := preload("res://tests/support/battle_trace_export.gd")
const STARTER_PATH := "res://10_Content/NewGame/defaults.tres"
const ENCOUNTER_PATH := "res://10_Content/Battle/Encounters/GuardDemo/guard_demo.tres"
const STRIKER := "a:striker"
const BOSS := "e:boss"
const PROBE_SKILL := "timeline_probe"
const COUNTER_SKILL := "timeline_counter"
const REWRITE_FIXTURES := "res://tests/fixtures/combat_rewrite/"
const GUARD := "a:guard"
const RESERVE := "a:reserve"


func test_hit_and_after_damage_application() -> void:
	var on_hit := _vulnerability_trial("hit_confirmed", "none")
	var after_damage := _vulnerability_trial("health_lost", "none")
	if not _check(on_hit.has("state") and after_damage.has("state"), "Resolve both power application timings"):
		return
	assert_eq(_actual_damage(on_hit), [15, 15, 15], "Confirmed-hit power affects the hit that applied it")
	assert_eq(_actual_damage(after_damage), [10, 15, 15], "After-damage power first affects the next hit")
	var hit_application := _operations(on_hit, "probe_apply")
	var late_application := _operations(after_damage, "probe_apply")
	if _check(hit_application.size() == 1 and late_application.size() == 1, "Each variant applies one power"):
		assert_eq(hit_application[0]["stage"], "hit_confirmed", "Expose the pre-calculation write")
		assert_eq(late_application[0]["stage"], "after_damage", "Expose the post-application write")
		_verify_vulnerability_formula(on_hit, hit_application[0], 0)
		_verify_vulnerability_formula(after_damage, late_application[0], 1)
	var path := OS.get_environment(BattleTraceExport.OUTPUT_ENV)
	if not path.is_empty():
		var report := BattleTraceExport.new("test_hit_and_after_damage_application")
		report.record_step({"event": "hit_confirmed"}, on_hit)
		report.record_step({"event": "health_lost"}, after_damage)
		assert_eq(report.write(path), OK)


func test_action_use_and_damage_use() -> void:
	var per_action := _vulnerability_trial("hit_confirmed", "action")
	var per_damage := _vulnerability_trial("hit_confirmed", "damage")
	if not _check(per_action.has("state") and per_damage.has("state"), "Resolve both power use scopes"):
		return
	assert_eq(_actual_damage(per_action), [15, 15, 15], "One action use covers the complete three-hit action")
	assert_eq(_actual_damage(per_damage), [15, 10, 10], "One damage use is exhausted by the first hit")
	var action_uses := _trace_kind(per_action, "power_use_consumed")
	var damage_uses := _trace_kind(per_damage, "power_use_consumed")
	if _check(action_uses.size() == 1 and damage_uses.size() == 1, "One use is settled in either scope"):
		var first := _facts(per_damage, "hit")[0] as Dictionary
		var action := _facts(per_action, "action_started")[0] as Dictionary
		assert_eq(action_uses[0]["stage"], "action_finish", "Action use is consumed after all its hits")
		assert_eq(action_uses[0]["action_id"], action["action_id"], "Use belongs to the completed action")
		assert_eq(damage_uses[0]["damage_id"], first["damage_id"], "Damage use belongs to the first damage instance")
	for outcome: Dictionary in [per_action, per_damage]:
		assert_true(outcome["state"]["units"][BOSS]["powers"].is_empty(), "The exhausted power is absent from the committed state")


func test_refreshed_power_keeps_its_unused_action_charge() -> void:
	var input := _prepare()
	if input == null:
		return
	var power := BattlePowerDefinition.new()
	power.id = "refresh_probe"
	power.display_name = "Refresh probe"
	power.use_scope = "action"
	power.uses = 1
	power.values = {Hook_DamageTaken.TAKEN_PERCENT: 150}
	_grant_probe(input.catalog, "hit_confirmed", power)
	var grant := input.catalog.power("probe_apply_power")
	grant.reactions.append(Fixture.reaction("probe_refresh", "health_lost", "source",
		[{"left": "event.skill", "compare": "eq", "right": PROBE_SKILL},
			{"left": "event.index", "compare": "eq", "right": 3}],
		[Fixture.operation("apply_power", "event.recipient", {}, power)]))
	var session := _open(input)
	if session == null:
		return
	var outcome := session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, PROBE_SKILL, BOSS)).to_dictionary()
	if not _check(outcome.has("state"), "Resolve a power refresh after the final hit"):
		return
	assert_eq(_actual_damage(outcome), [15, 15, 15], "The first instance affects all three hits")
	var powers: Dictionary = outcome["state"]["units"][BOSS]["powers"]
	var refreshed: Dictionary = powers.get(BattlePowerInstance.key(power, BOSS, STRIKER), {})
	assert_eq(refreshed.get("remaining_uses", 0), 1, "The new instance has not affected any hit")
	assert_eq(_trace_kind(outcome, "power_use_consumed").size(), 0, "The old use is not charged to the new instance")


func test_dot_at_round_start_reuses_damage_and_defeat() -> void:
	var input := _prepare()
	if input == null:
		return
	input.catalog.unit("boss").hp = 35
	var tick := _rule("timeline_dot", "round_started", "field",
		[{"left": "event.side", "compare": "eq", "right": "enemy"}],
		[Fixture.operation("request_damage", "power.holder", {"source": "power.source", "power_percent": 30})])
	var power := BattlePowerDefinition.new()
	power.id = "probe_dot"
	power.display_name = "Test DOT"
	power.reactions = [tick]
	_grant_probe(input.catalog, "hit_confirmed", power)
	var session := _open(input)
	if session == null:
		return
	var opening := session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, PROBE_SKILL, BOSS)).to_dictionary()
	if not _check(opening.has("state") and opening["state"]["units"][BOSS]["hp"] == 5, "Leave the afflicted target alive for the DOT tick"):
		return
	var closed := _finish_player_turn(session, input.catalog, "e:left")
	if not _check(closed.has("state"), "Advance to the enemy side turn and resolve its DOT"):
		return
	var ticks := _facts(closed, "hit").filter(func(fact): return not fact["confirms_hit"])
	var defeats := _facts(closed, "unit_defeated")
	if not _check(ticks.size() == 1 and defeats.size() == 1, "One DOT tick produces one damage and one defeat fact"):
		return
	var dot := ticks[0] as Dictionary
	assert_eq(dot["source"], STRIKER, "The DOT source is the power applier")
	assert_eq(dot["requested_target"], BOSS, "The DOT requests damage on the power holder")
	assert_eq(dot["selected_target"], "", "The DOT originates without a skill selection")
	assert_eq(dot["recipient"], BOSS, "The DOT writes to its requested target")
	assert_eq(dot["pending_damage"], 10, "DOT passes through the shared damage calculation")
	assert_eq(dot["actual_damage"], 5, "Actual loss is capped at the remaining HP")
	assert_eq(closed["state"]["units"][BOSS]["hp"], 0, "The DOT defeat changes committed unit state")
	assert_eq(dot["round_id"], closed["state"]["round_id"], "DOT belongs to the new enemy Round")
	assert_eq(dot["turn_id"], "", "The enemy Round Prepare has no personal Turn")
	assert_true(not dot["damage_id"].is_empty() and not dot["confirms_hit"] and dot["action_id"].is_empty(),
		"A side-start DOT has its own damage identity without a hit or action identity")
	assert_eq(defeats[0]["damage_id"], dot["damage_id"], "Defeat refers to the DOT damage instance")
	var requests := _trace_kind(closed, "damage_requested").filter(func(entry): return entry["damage_id"] == dot["damage_id"])
	if _check(requests.size() == 1, "Find the DOT request by damage identity"):
		assert_true(not requests[0]["details"]["request_operation_source"]["event_id"].is_empty(), "DOT retains the originating turn event")
		assert_true(not requests[0]["details"]["request_operation_source"]["power_instance_id"].is_empty(),
			"DOT retains the applied power identity")
	var dot_events := _trace_kind(closed, "event").filter(func(entry): return entry["damage_id"] == dot["damage_id"])
	var event_names := dot_events.map(func(entry): return entry["event"])
	assert_eq(event_names, ["health_lost", "unit_defeated", "damage_finished"],
		"DOT uses shared application and defeat contracts and skips contact contracts")


func test_counterattack_finishes_inside_the_enemy_turn() -> void:
	var input := _prepare()
	if input == null:
		return
	input.catalog.unit("left").hp = 500
	var attack := Fixture.damage_skill("timeline_two_hits", 2, 30, 18)
	attack.skill_type = "skill_2"
	Fixture.equip(input.catalog, input.catalog.unit("boss"), attack)
	var counter_skill := Fixture.damage_skill(COUNTER_SKILL, 1, 30)
	counter_skill.energy_cost = 2
	var counter := _rule("probe_counter", "health_lost", "target",
		[{"left": "event.source", "compare": "eq", "right": BOSS}],
		[Fixture.operation("request_action", "event.source", {}, counter_skill)])
	counter.once_per = "action"
	var power := BattlePowerDefinition.new()
	power.id = "probe_counter_stance"
	power.display_name = "Test counter stance"
	power.reactions = [counter]
	var stance := _rule("probe_stance", "round_started", "field",
		[{"left": "event.side", "compare": "eq", "right": "enemy"}],
		[Fixture.operation("apply_power", "power.holder", {}, power)])
	_grant(input.catalog, stance)
	var session := _open(input, {"a:medic": 0, "a:breaker": 0, GUARD: 0})
	if session == null:
		return
	var player_end := _finish_player_turn(session, input.catalog, "e:left")
	if not _check(player_end.has("state") and player_end["state"]["phase"] == "enemy", "Enter the enemy window through normal actions"):
		return
	var before := session.checkpoint()
	var enemy_intent := session.next_enemy_intent()
	if not _check(enemy_intent != null and enemy_intent.skill == attack.id and enemy_intent.selected_target == STRIKER,
			"Ordinary enemy AI selects its equipped two-hit skill against the living striker"):
		return
	var action_update := session.submit(enemy_intent)
	var resolved := action_update.to_dictionary()
	if not _check(resolved.has("state"), "Resolve the enemy skill and queued counterattack"):
		return
	var shots := _facts(resolved, "action_started")
	var hits := _facts(resolved, "hit")
	if not _check(shots.size() == 2 and hits.size() == 3, "One counter is queued from the enemy's two-hit attack"):
		return
	var parent := shots[0] as Dictionary
	var child := shots[1] as Dictionary
	assert_eq(parent["source"], BOSS, "The enclosing action belongs to the enemy")
	assert_eq(child["source"], STRIKER, "The counter is performed by the stricken ally")
	assert_eq(child["skill"], COUNTER_SKILL, "Resolve the referenced counter skill")
	assert_true(parent["action_id"] != child["action_id"], "The counter has an independent action identity")
	assert_eq(child["parent_action_id"], parent["action_id"], "Link the counter to its parent")
	assert_eq(hits.map(func(fact): return fact["action_id"]),
		[parent["action_id"], parent["action_id"], child["action_id"]], "The parent completes both hits before the counter")
	assert_eq(hits[2]["actual_damage"], 10, "Counterattack uses the shared damage calculation")
	var queued := _trace_kind(resolved, "request_checked")
	var triggers := _operations(resolved, "probe_counter")
	if _check(queued.size() == 1 and triggers.size() == 1, "Record exactly one derived request"):
		assert_eq(hits[2]["request_id"], queued[0]["details"]["request_id"], "The counter's direct hit inherits its queued cast")
		assert_eq(hits[2]["request_operation_source"], queued[0]["details"]["request"]["request_operation_source"])
		assert_eq(queued[0]["details"]["request"]["request_operation_source"]["event_id"], triggers[0]["event_id"],
			"Link the request to its actual damage event")
		assert_eq(queued[0]["details"]["request"]["request_operation_source"]["share_id"], hits[0]["share_id"],
			"Link the request to the exact share that triggered it")
		assert_eq(queued[0]["details"]["action"]["request_operation_source"]["share_id"], hits[0]["share_id"],
			"Carry the share identity through to the derived action")
	var finishes := _trace_kind(resolved, "event").filter(func(row): return row["event"] == "action_finished")
	assert_eq(finishes.size(), 2, "Both skills finish in one publication")
	assert_eq(resolved["state"]["step"], int(before["step"]) + 1, "Publish main and derived actions in one update")
	var after: Dictionary = resolved["state"]
	assert_eq(BattleTurnState.turn_id(after), enemy_intent.turn_id)
	assert_eq(child["turn_id"], enemy_intent.turn_id, "The counter inherits the enemy personal Turn")
	assert_eq(after["round_id"], before["round_id"], "No faction Round refresh occurs")
	assert_eq(after["turns"].get(STRIKER, {}), before["turns"].get(STRIKER, {}),
		"The counter grants no regular personal Turn")
	assert_eq(after["units"][STRIKER]["energy"], before["units"][STRIKER]["energy"] - 36 - counter_skill.energy_cost,
		"The counter pays skill cost after both incoming pose losses")
	var completed := session.complete_playback(action_update.window.playback_id).to_dictionary()
	if not _check(completed.has("state"), "Finish the boss Turn after playback"):
		return
	var next := session.next_enemy_intent()
	assert_true(next != null and next.actor == "e:left", "Resume the next enemy action")
	var observer := ObserverProbe.open(resolved)
	var checked := ObserverProbe.find(observer, func(r): return r.kind == "request_checked" and r.action_id == child.action_id)
	if _check(not checked.is_empty(), "Locate the counter's checked request"):
		var text := ObserverProbe.reveal(observer, checked)
		assert_true("parent_action_id" in text and String(parent.action_id) in text and "额外行动调度" in text,
			"Expanded evidence shows counter ancestry and dispatch stage")
	observer.free()
	var trace_path := OS.get_environment(BattleTraceExport.OUTPUT_ENV)
	if not trace_path.is_empty():
		var report := BattleTraceExport.new("enemy_action_counterattack", BattleCatalogReport.describe(input.catalog))
		report.record_step(enemy_intent.to_dictionary(), resolved)
		assert_eq(report.write(trace_path), OK, "Export the main action and its completed counterattack")


func test_dot_counteraction_uses_the_turn_handoff() -> void:
	var report := BattleTraceExport.new("dot_counteraction")
	for frequency: String in ["action", "damage"]:
		var resolved := _dot_counter_trial(frequency)
		if not _check(resolved.has("state"), "Publish the turn opening in the %s variant" % frequency):
			return
		report.record_step({"test_frequency": frequency}, resolved)
		var hits := _dot_hits(resolved)
		var finishes := _trace_kind(resolved, "damage_finished").filter(func(row): return row["action_id"].is_empty())
		var enqueued := _trace_kind(resolved, "turn_damage_request_enqueued")
		var taken_batches := _trace_kind(resolved, "turn_damage_batch_taken")
		if not _check(hits.size() == 2 and finishes.size() == 2 and enqueued.size() == 2 and taken_batches.size() == 1,
				"Take two queued requests in one batch and finish two DOT instances"):
			return
		assert_true(hits[0]["hp"] > 0 and hits[1]["hp"] == 0, "Only the second DOT defeats the counterattacker")
		assert_eq(finishes.map(func(row): return row["damage_id"]), hits.map(func(hit): return hit["damage_id"]))
		var origins: Array = taken_batches[0]["details"]["requests"]
		assert_eq(origins.map(func(request): return request["request_id"]),
			enqueued.map(func(row): return row["details"]["request_id"]), "Batch take retains the actual FIFO request IDs")
		var damage_starts := _trace_kind(resolved, "damage_requested").filter(func(row): return row["action_id"].is_empty())
		assert_eq(damage_starts.map(func(row): return row["details"]["request_id"]),
			origins.map(func(request): return request["request_id"]), "Each DOT result traces back to its original queue item")
		assert_true(taken_batches[0]["sequence"] < finishes[0]["sequence"])
		var events := _trace_kind(resolved, "event").filter(func(row):
			return row["event"] == "health_lost" and row["damage_id"] == hits[0]["damage_id"])
		if not _check(events.size() == 1, "Find the first DOT's actual damage event"):
			return
		var first: Dictionary = events[0]
		assert_eq(first["action_id"], "", "The first DOT has a damage identity outside any action")
		assert_eq(first["dimension"], "communication")
		var requests := _trace_kind(resolved, "action_request_enqueued")
		var taken := _trace_kind(resolved, "action_request_taken")
		var checked := _trace_kind(resolved, "request_checked")
		var request_id := ""
		if frequency == "action":
			var filtered := _trace_kind(resolved, "reaction_ineligible").filter(func(row):
				return row["event_id"] == first["event_id"] and row["details"]["reaction_id"] == "probe_dot_counter")
			if _check(filtered.size() == 1, "The rule is inspected at the actual damage event"):
				assert_eq(filtered[0]["details"]["reason"], "trigger_scope_unavailable")
			assert_true(requests.is_empty() and taken.is_empty() and checked.is_empty(), "Missing action identity produces no request")
		else:
			if not _check(requests.size() == 1 and taken.size() == 1 and checked.size() == 1,
					"The first DOT produces one request which is taken and revalidated"):
				return
			request_id = requests[0]["details"]["request_id"]
			assert_true(not request_id.is_empty())
			assert_eq(requests[0]["event_id"], first["event_id"], "The request is created during the first DOT callback")
			assert_eq(taken[0]["details"]["request_id"], request_id)
			assert_eq(checked[0]["details"]["request_id"], request_id)
			assert_eq(checked[0]["details"]["request"]["request_operation_source"]["event_id"], first["event_id"])
			var source: Dictionary = checked[0]["details"]["request"]["request_operation_source"]
			assert_eq(source["share_id"], hits[0]["share_id"])
			assert_true(not source["power_instance_id"].is_empty())
			assert_true(requests[0]["sequence"] < finishes[0]["sequence"]
				and finishes[1]["sequence"] < taken[0]["sequence"]
				and taken[0]["sequence"] < checked[0]["sequence"], "Take the action only after both DOTs finish")
			assert_false(checked[0]["details"]["accepted"])
			assert_eq(checked[0]["details"]["reason"], "actor_defeated", "The current table already reflects the second DOT")
		assert_eq(_facts(resolved, "action_started").size(), 0, "No counterattack executes")
		assert_eq(_trace_kind(resolved, "candidate_ready").size(), 1, "Publish one settled candidate")
		_assert_dot_counter_observer_window(resolved, first, request_id)
	var output_path := OS.get_environment(BattleTraceExport.OUTPUT_ENV)
	if not output_path.is_empty():
		if _check(report.write(output_path) == OK, "Write the two real settlement traces in one report"):
			var exported: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(output_path))
			_assert_counter_export(exported)


func _dot_counter_trial(frequency: String) -> Dictionary:
	var input := _prepare()
	if input == null:
		return {}
	input.catalog.unit("boss").hp = 1000
	var dot := _opening_tick("probe_dot_pair", "round_started", 8)
	dot.operations.append(
		Fixture.operation("request_damage", "power.holder", {"source": "power.source", "power_percent": 10000}))
	_grant(input.catalog, dot)
	var counter_skill := BattleSkill.new()
	counter_skill.id = "probe_dot_counter_self"
	counter_skill.display_name = "DOT counteraction probe"
	counter_skill.target_rule = BattleSkill.Target.SELF
	counter_skill.effects = [Fixture.operation("change_energy", "action.actor", {"amount": 1})]
	var counter := _rule("probe_dot_counter", "health_lost", "target", [
		{"left": "event.confirms_hit", "compare": "eq", "right": false},
		{"left": "event.defeated", "compare": "eq", "right": false},
	], [Fixture.operation("request_action", "event.recipient", {}, counter_skill)])
	counter.once_per = frequency
	_grant(input.catalog, counter)
	var session := _open(input)
	return {} if session == null else _finish_player_turn(session, input.catalog, BOSS)


func _assert_dot_counter_observer_window(result: Dictionary, first_event: Dictionary, request_id: String) -> void:
	var observer := ObserverProbe.open(result)
	var event_id: String = first_event.event_id
	var event := ObserverProbe.find(observer, func(r): return r.kind == "event" and r.event_id == event_id)
	if _check(not event.is_empty(), "Find the actual DOT event in the settlement transcript"):
		var text := ObserverProbe.reveal(observer, event)
		assert_true(first_event.damage_id in text and '"action_id": ""' in text)
	var queued := ObserverProbe.find(observer, func(r): return r.kind == "action_request_enqueued" and r.event_id == event_id)
	if request_id.is_empty():
		var excluded := ObserverProbe.find(observer, func(r): return r.kind == "reaction_ineligible" and r.event_id == event_id)
		assert_true(queued.is_empty() and not excluded.is_empty())
		if not excluded.is_empty():
			assert_true("trigger_scope_unavailable" in ObserverProbe.reveal(observer, excluded))
	else:
		var condition := ObserverProbe.find(observer, func(r): return r.kind == "reaction_conditions" and r.event_id == event_id)
		var taken := ObserverProbe.find(observer, func(r): return r.kind == "action_request_taken" and r.details.request_id == request_id)
		var check := ObserverProbe.find(observer, func(r): return r.kind == "request_checked" and r.details.request_id == request_id)
		if _check(not queued.is_empty() and not condition.is_empty() and not taken.is_empty() and not check.is_empty(), "One request spans the original event, enqueue, take and refusal"):
			assert_true("event.defeated" in ObserverProbe.reveal(observer, condition))
			assert_eq(queued.raw.details.request_id, request_id)
			assert_true(queued.row.sequence < taken.row.sequence and taken.row.sequence < check.row.sequence)
			var text := ObserverProbe.reveal(observer, check)
			assert_true("actor_defeated" in text and request_id in text and event_id in text)
	observer.free()


func _assert_counter_export(exported: Dictionary) -> void:
	var steps: Array = exported.get("steps", [])
	if not _check(steps.size() == 2, "The saved report contains both frequency variants"):
		return
	assert_eq(steps.map(func(step): return step["intent"]["test_frequency"]), ["action", "damage"])
	var resolved: Dictionary = steps[1]["result"]
	var enqueued := _trace_kind(resolved, "action_request_enqueued")
	var taken := _trace_kind(resolved, "action_request_taken")
	var checked := _trace_kind(resolved, "request_checked")
	if _check(enqueued.size() == 1 and taken.size() == 1 and checked.size() == 1, "The exported trace retains the full request handoff"):
		assert_eq(enqueued[0]["details"]["request_id"], taken[0]["details"]["request_id"])
		assert_eq(taken[0]["details"]["request_id"], checked[0]["details"]["request_id"])
		assert_eq(enqueued[0]["event_id"], checked[0]["details"]["request"]["request_operation_source"]["event_id"])


func test_derived_fifo_keeps_an_existing_request_ahead_of_a_new_descendant() -> void:
	var input := _prepare()
	if input == null:
		return
	var primary := Fixture.damage_skill("probe_fifo_primary", 1, 0)
	var first := Fixture.damage_skill("probe_fifo_a", 1, 0)
	var second := Fixture.damage_skill("probe_fifo_b", 1, 0)
	var third := Fixture.damage_skill("probe_fifo_c", 1, 0)
	_equip(input.catalog, "striker", primary)
	_grant(input.catalog, _rule("probe_fifo_pair", "action_finished", "source", [
		{"left": "event.skill", "compare": "eq", "right": primary.id},
	], [
		Fixture.operation("request_action", "event.selected_target", {}, first),
		Fixture.operation("request_action", "event.selected_target", {}, second),
	]))
	_grant(input.catalog, _rule("probe_fifo_descendant", "action_finished", "source", [
		{"left": "event.skill", "compare": "eq", "right": first.id},
	], [Fixture.operation("request_action", "event.selected_target", {}, third)]))
	var session := _open(input)
	if session == null:
		return
	var resolved := session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, primary.id, BOSS)).to_dictionary()
	if not _check(resolved.has("state"), "Execute all descendants under one published action chain"):
		return
	var shots := _facts(resolved, "action_started")
	assert_eq(shots.map(func(shot): return shot["skill"]), [primary.id, first.id, second.id, third.id],
		"A's new descendant C waits for the older B")
	var enqueued := _trace_kind(resolved, "action_request_enqueued")
	var taken := _trace_kind(resolved, "action_request_taken")
	if _check(enqueued.size() == 3 and taken.size() == 3, "All three requests enqueue and leave the live queue"):
		var request_ids := enqueued.map(func(row): return row["details"]["request_id"])
		assert_eq(taken.map(func(row): return row["details"]["request_id"]), request_ids)
		assert_true(taken[0]["sequence"] < enqueued[2]["sequence"] and enqueued[2]["sequence"] < taken[1]["sequence"],
			"C enters the queue while A executes and B still waits")
	assert_eq(_trace_kind(resolved, "candidate_ready").size(), 1)


func test_power_clocks_follow_their_own_boundaries() -> void:
	var input := _prepare()
	if input == null:
		return
	for definition in input.catalog.units:
		definition.hp = 500
	var encounter := input.catalog.encounter.duplicate() as BattleEncounter
	encounter.setup = encounter.setup.duplicate() as BattleEncounterSetup
	encounter.setup.hp_overrides = {}
	input.catalog.encounter = encounter
	var round_power := BattlePowerDefinition.new()
	round_power.id = "round_clock"
	round_power.display_name = "Round clock"
	round_power.duration_clock = "round"
	round_power.duration = 1
	round_power.reactions = [_rule("round_clock_last_tick", "round_ended", "field",
		[{"left": "event.side", "compare": "eq", "right": "ally"}],
		[Fixture.operation("request_damage", "power.holder", {"source": "power.source", "power_percent": 7})])]
	var cycle_power := BattlePowerDefinition.new()
	cycle_power.id = "cycle_clock"
	cycle_power.display_name = "Cycle clock"
	cycle_power.duration_clock = "cycle"
	cycle_power.duration = 1
	cycle_power.reactions = [_rule("cycle_clock_last_effect", "cycle_ended", "field", [],
		[Fixture.operation("change_energy", "power.holder", {"amount": -1})])]
	var rule := _rule("apply_clocks", "cycle_started", "field",
		[{"left": "event.cycle", "compare": "eq", "right": 1}], [
			Fixture.operation("apply_power", "power.holder", {}, round_power),
			Fixture.operation("apply_power", "power.holder", {}, cycle_power),
		])
	_grant(input.catalog, rule)
	var session := _open(input)
	if session == null:
		return
	assert_eq(_active_clocks(session.checkpoint(), [round_power.id, cycle_power.id]),
		[round_power.id, cycle_power.id], "Both clocks begin when applied")
	var enemy_turn := _finish_player_turn(session, input.catalog, BOSS)
	if not _check(enemy_turn.has("state") and enemy_turn["state"]["phase"] == "enemy", "Reach the enemy turn"):
		return
	assert_eq(_active_clocks(enemy_turn["state"], [round_power.id, cycle_power.id]),
		[cycle_power.id], "Only the holder's faction Round Power expired")
	var round_expiry := _trace_kind(enemy_turn, "power_duration").filter(
		func(row): return row["details"]["before"]["definition"] == round_power.id)
	var damage_finish := _trace_kind(enemy_turn, "damage_finished").filter(func(row): return row["action_id"].is_empty())
	if _check(round_expiry.size() == 1 and damage_finish.size() == 1, "The expiring Round Power creates its final tick"):
		assert_true(damage_finish[0]["sequence"] < round_expiry[0]["sequence"],
			"Finish resolves the queued tick before expiring its Power")
	var closed := {}
	for step in range(3):
		closed = _complete_skill(session, session.next_enemy_intent())
		if not _check(closed.has("state"), "Resolve scheduled enemy action %d" % step):
			return
	assert_eq(BattleRoundState.cycle(closed["state"]), 2, "Advance the complete cycle")
	assert_true(_active_clocks(closed["state"], [round_power.id, cycle_power.id]).is_empty(),
		"Cycle Power expires after both factions finish")
	var cycle_effect := _operations(closed, "cycle_clock_last_effect")
	var cycle_expiry := _trace_kind(closed, "power_duration").filter(
		func(row): return row["details"]["before"]["definition"] == cycle_power.id)
	if _check(cycle_effect.size() == 1 and cycle_expiry.size() == 1, "The expiring Cycle Power has its closing effect"):
		assert_true(cycle_effect[0]["sequence"] < cycle_expiry[0]["sequence"],
			"Cycle Finish runs the closing rule before expiry")


func test_personal_power_limits_survive_switching_and_ultimate_insertion() -> void:
	var input := _prepare()
	if input == null:
		return
	input.catalog.unit("boss").hp = 500
	var fast := Fixture.damage_skill("probe_fast_turn", 1, 3)
	fast.immediate = true
	_equip(input.catalog, "striker", fast)
	var ally_skill := Fixture.damage_skill("probe_other_turn", 1, 3)
	_equip(input.catalog, "guard", ally_skill)
	var finishing := Fixture.damage_skill("probe_finish_turn", 1, 3)
	finishing.skill_type = "skill_2"
	Fixture.equip(input.catalog, input.catalog.unit("striker"), finishing)
	var ultimate := Fixture.damage_skill("probe_insert_turn", 1, 3)
	ultimate.charge_cost = 100
	ultimate.skill_type = "ultimate"

	Fixture.equip(input.catalog, input.catalog.unit("striker"), ultimate)
	input.modifiers = {"units": {"striker": {"opening_charge_delta": 100}}}
	var clock := BattlePowerDefinition.new()
	clock.id = "probe_personal_clock"
	clock.display_name = "Personal clock"
	clock.duration_clock = "turn_finish"
	clock.duration = 1
	var response := _rule("probe_personal_limit", "action_finished", "field", [],
		[Fixture.operation("change_energy", "power.holder", {"amount": -1})])
	response.once_per = "turn"
	clock.reactions = [response]
	Fixture.give_power(input.catalog, input.catalog.unit("striker"), clock)
	var session := _open(input)
	if session == null:
		return
	var turn_ids: Array[String] = []
	var requests := [{"actor": STRIKER, "skill": fast.id}, {"actor": STRIKER, "skill": ultimate.id},
		{"actor": GUARD, "skill": ally_skill.id}, {"actor": STRIKER, "skill": finishing.id}]
	for index in requests.size():
		var request: Dictionary = requests[index]
		var intent := BattleIntent.action(session.current_opportunity(), request["actor"], request["skill"], BOSS)
		if index == 1:
			intent = BattleIntent.ultimate(session.current_opportunity(), STRIKER, ultimate.id, BOSS)
		var update := session.submit(intent)
		if not _check(update.error.is_empty(), "Resolve skill %s in its own turn" % request["skill"]):
			return
		var action := update.to_dictionary()
		var shots := _facts(action, "action_started")
		if not _check(shots.size() == 1, "Each requested skill plays once"):
			return
		turn_ids.append(shots[0]["turn_id"])
		assert_eq(_operations(action, response.id).size(), 0 if index == 3 else 1,
			"The shared Power reacts once per personal identity")
		var completed := session.complete_playback(update.window.playback_id)
		if not _check(completed.error.is_empty(), "Complete playback for %s" % request["skill"]):
			return
		assert_eq(_active_clocks(completed.state, [clock.id]), [] if index == 3 else [clock.id],
			"Only the holder's regular personal Finish expires this clock")
	assert_ne(turn_ids[0], turn_ids[1], "The ultimate owns an inserted Turn")
	assert_ne(turn_ids[0], turn_ids[2], "The other actor has a distinct regular Turn")
	assert_eq(turn_ids[0], turn_ids[3], "Switching back resumes the original regular Turn")


func _active_clocks(state: Dictionary, ids: Array[String]) -> Array[String]:
	var clocks: Array[String] = []
	for id: String in ids:
		if not Fixture.starting_power(state["units"][STRIKER], id).is_empty():
			clocks.append(id)
	return clocks


func test_failed_vulnerability_application_does_not_leak_to_next_target() -> void:
	var input := _prepare()
	if input == null:
		return
	var authored := load(REWRITE_FIXTURES + "vulnerability.tres") as BattlePowerDefinition
	var vulnerability := authored.duplicate() as BattlePowerDefinition
	vulnerability.tags = PackedStringArray(["vulnerability"])
	Fixture.give_power(input.catalog, input.catalog.unit("boss"), vulnerability)
	var immunity := BattlePowerDefinition.new()
	immunity.id = "test_vulnerability_immunity"
	immunity.display_name = "Vulnerability immunity"
	immunity.values = {"power_immunity_tags": ["vulnerability"]}
	Fixture.give_power(input.catalog, input.catalog.unit("left"), immunity)
	var sweep := Fixture.damage_skill("test_vulnerability_sweep", 1, 30)
	sweep.effects[0].distribution = BattleOperationSpec.Distribution.GROUP

	_equip(input.catalog, "striker", sweep)
	_grant(input.catalog, _rule("test_failed_vulnerability", "hit_confirmed", "source", [
		{"left": "event.requested_target", "compare": "eq", "right": "e:left"},
	], [Fixture.operation("apply_power", "event.requested_target", {}, vulnerability)]))
	var session := _open(input)
	if session == null:
		return
	var existing := Fixture.starting_power(session.checkpoint()["units"][BOSS], vulnerability.id)
	var result := session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, sweep.id, "e:left")).to_dictionary()
	if not _check(result.has("state"), "Resolve the same sweep across vulnerable and unaffected recipients"):
		return
	var calculated := _trace_kind(result, "damage_calculated")
	var reads := _trace_kind(result, "damage_formula_inputs")
	var mounts := _operations(result, "test_failed_vulnerability")
	if not _check(calculated.size() == 3 and reads.size() == 3 and mounts.size() == 1,
			"Read all three recipients and attempt the first recipient's attachment"):
		return
	assert_eq(calculated.map(func(row): return row["details"]["recipient"]), ["e:left", BOSS, "e:right"])
	assert_eq(mounts[0]["damage_id"], reads[0]["damage_id"], "The failed application belongs to the first recipient")
	assert_eq(mounts[0]["details"]["reason"], "power_application_immune")
	assert_true(mounts[0]["sequence"] < reads[0]["sequence"], "The formula reads after the rejected write")
	assert_true(calculated[0]["damage_id"] != calculated[1]["damage_id"]
		and calculated[1]["damage_id"] != calculated[2]["damage_id"], "Each recipient has its own damage")
	assert_eq(_actual_damage(result), [10, 15, 10], "Only the already vulnerable second recipient gains a single multiplier")
	_assert_modifier(calculated[0], "", "")
	_assert_modifier(calculated[1], existing["instance_id"], BOSS)
	_assert_modifier(calculated[2], "", "")
	assert_eq(reads.map(func(row): return row["details"]["modifiers"].size()), [0, 1, 0])


func test_two_hits_settle_before_applying_vulnerability_to_original_target() -> void:
	var report := BattleTraceExport.new("test_two_hits_settle_before_applying_vulnerability_to_original_target")
	for variant: String in ["survives", "defeated", "separate_effects"]:
		var original_survives := variant != "defeated"
		var separate_effects := variant == "separate_effects"
		var input := _prepare()
		if input == null:
			return
		var skill := load(REWRITE_FIXTURES + "two_hits_then_apply.tres") as BattleSkill
		if separate_effects:
			skill = skill.duplicate() as BattleSkill
			var single := skill.effects[0].duplicate() as BattleOperationSpec
			single.segments = 1
			skill.effects = [single, single, skill.effects[1]]
		if not original_survives:
			skill = skill.duplicate() as BattleSkill
			skill.effects.append(Fixture.operation("change_energy", "action.actor", {"amount": -1}))
		input.catalog.unit("boss").hp = 500 if original_survives else 1
		_equip(input.catalog, "striker", skill)
		var session := _open(input)
		if session == null:
			return
		var result := session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, skill.id, BOSS)).to_dictionary()
		if not _check(result.has("state"), "Run the authored two-hit then apply effect sequence"):
			return
		var configured_effects := skill.effects.map(func(spec): return spec.describe())
		report.record_step({"variant": variant, "skill": skill.id, "selected_target": BOSS,
			"effects": configured_effects}, result)
		var hits := _facts(result, "hit")
		var finishes := _trace_kind(result, "damage_finished")
		var mounted := _facts(result, "power_changed").filter(func(fact):
			return fact.get("after", {}).get("definition") == "test_existing_vulnerability")
		var expected_hits := 2 if original_survives else 1
		if not _check(hits.size() == expected_hits and finishes.size() == expected_hits,
				"Each issued hit finishes, and a defeated main target stops the remaining hit"):
			return
		for hit: Dictionary in hits:
			assert_eq(hit["selected_target"], BOSS)
			assert_eq(hit["requested_target"], BOSS)
			assert_eq(hit["recipient"], BOSS)
		assert_eq(_actual_damage(result), [10, 10] if original_survives else [1],
			"The finishing effect does not modify any hit")
		assert_eq(finishes.map(func(row): return row["damage_id"]), hits.map(func(hit): return hit["damage_id"]))
		var damage_effects := _trace_kind(result, "operation").filter(func(row):
			return row["details"]["operation"] == "deal_damage")
		assert_eq(damage_effects.size(), 2 if separate_effects else 1)
		assert_eq(finishes.map(func(row): return row["operation_source"]["effect_index"]),
			[1, 2] if separate_effects else ([1, 1] if original_survives else [1]),
			"Each damage identity retains its originating effect")
		assert_eq(finishes.map(func(row): return row["hit_index"]),
			[1, 1] if separate_effects else ([1, 2] if original_survives else [1]))
		var settled_ids := []
		for operation in damage_effects:
			assert_eq(operation["details"]["outcome"], "settled")
			for visit in operation["details"]["visits"]:
				if visit.has("damage_id"):
					settled_ids.append(visit["damage_id"])
		assert_eq(settled_ids, hits.map(func(hit): return hit["damage_id"]))
		var effects := _trace_kind(result, "operation")
		var mount: Dictionary = effects[-1]
		assert_eq(mount["details"]["operation"], "apply_power")
		assert_eq(mount["details"]["outcome"], "write" if original_survives else "skipped")
		assert_true(finishes[-1]["sequence"] < mount["sequence"])
		if original_survives and _check(mounted.size() == 1, "Apply exactly one Power when the chosen enemy survives"):
			assert_eq(mounted[0]["target"], BOSS, "The attachment uses the selected original instead of a computed recipient")
			assert_eq(mounted[0]["damage_id"], "", "The attachment has no active damage context")
			var changed := _trace_kind(result, "power_changed").filter(func(row):
				return row["details"].get("after", {}).get("instance_id") == mounted[0]["power_instance_id"])
			if _check(changed.size() == 1, "Record a single state write for the effect"):
				assert_true(changed[0]["sequence"] > finishes[-1]["sequence"], "The final damage has closed before the attachment")
		else:
			assert_true(mounted.is_empty(), "A defeated original is ineligible for the finishing attachment")
			assert_true(result["state"]["units"]["e:left"]["powers"].is_empty(), "The attachment does not move to another enemy")
			var drain: Dictionary = effects[-2]
			assert_eq(drain["details"]["operation"], "change_energy")
			assert_eq(drain["details"]["outcome"], "write", "The self effect still executes")
			assert_true(drain["sequence"] < mount["sequence"], "The skill finishes primary effects before its post-effect attachment")
		_assert_skill_operation_observer_window(result, mount, original_survives)
	var path := OS.get_environment(BattleTraceExport.OUTPUT_ENV)
	if not path.is_empty():
		assert_eq(report.write(path), OK)


func _assert_skill_operation_observer_window(result: Dictionary, mount: Dictionary, original_survives: bool) -> void:
	var observer := ObserverProbe.open(result)
	var finished := ObserverProbe.find(observer, func(r): return r.kind == "damage_finished" and r.action_id == mount.action_id)
	var applied := ObserverProbe.find(observer, func(r): return r == mount)
	assert_false(finished.is_empty(), "The transcript retains the explicit damage Finish")
	if _check(not applied.is_empty(), "Locate the final skill operation"):
		var text := ObserverProbe.reveal(observer, applied)
		assert_true(("即时写入" if original_survives else "跳过") in text
			and "e:boss" in text and "effect_index" in text,
			"The expanded operation reports outcome, target and authored effect ordinal")
	observer.free()


func test_action_power_survives_both_hits_then_clears_before_derived_action() -> void:
	var input := _prepare()
	if input == null:
		return
	input.catalog.unit("boss").hp = 1000
	var action_skill := load(REWRITE_FIXTURES + "action_power_two_hits.tres") as BattleSkill
	var plain_skill := Fixture.damage_skill("test_after_action_power", 1, 30)
	_equip(input.catalog, "striker", action_skill)
	plain_skill.skill_type = "skill_2"
	Fixture.equip(input.catalog, input.catalog.unit("striker"), plain_skill)
	_grant(input.catalog, _rule("test_after_power_reaction", "action_finished", "source", [
		{"left": "event.skill", "compare": "eq", "right": action_skill.id},
	], [Fixture.operation("request_action", "event.selected_target", {}, plain_skill)]))
	Fixture.give_reaction(input.catalog, input.catalog.unit("boss"), _opening_tick("test_isolated_dot", "round_started", 30))
	var session := _open(input)
	if session == null:
		return
	var action_update := session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, action_skill.id, BOSS))
	var result := action_update.to_dictionary()
	if not _check(result.has("state"), "Resolve two boosted hits and the derived action through the session"):
		return
	var reads := _trace_kind(result, "damage_calculated")
	var finishes := _trace_kind(result, "damage_finished")
	var cleared := _trace_kind(result, "action_power_cleared")
	var shots := _facts(result, "action_started")
	if not _check(reads.size() == 3 and cleared.size() == 1 and finishes.size() == 3 and shots.size() == 2,
			"Capture one temporary instance across two parent hits and a child"):
		return
	var identity: String = cleared[0]["details"]["power_instance_id"]
	assert_true(not identity.is_empty(), "The cleared ActionPower has a traceable instance identity")
	_assert_modifier(reads[0], identity, STRIKER, 18)
	_assert_modifier(reads[1], identity, STRIKER, 18)
	_assert_modifier(reads[2], "", "")
	assert_eq(_actual_damage(result), [18, 18, 10])
	assert_eq(reads.map(func(row): return row["action_id"]), [shots[0]["action_id"], shots[0]["action_id"], shots[1]["action_id"]])
	assert_true(shots[0]["action_id"] != shots[1]["action_id"] and shots[1]["parent_action_id"] == shots[0]["action_id"])
	assert_eq(cleared[0]["action_id"], shots[0]["action_id"])
	assert_true(finishes[1]["sequence"] < cleared[0]["sequence"] and cleared[0]["sequence"] < reads[2]["sequence"],
		"The parent clears after its second damage and before the child's damage")
	if not _check(session.complete_playback(action_update.window.playback_id).error.is_empty(), "Complete the immediate skill's playback"):
		return
	var later := session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, plain_skill.id, BOSS)).to_dictionary()
	if not _check(later.has("state"), "The later ordinary action reaches the same target"):
		return
	assert_eq(_actual_damage(later), [10], "A later action owns no previous ActionPower")
	_assert_modifier(_trace_kind(later, "damage_calculated")[0], "", "")
	var closed := _finish_player_turn(session, input.catalog, BOSS)
	if not _check(closed.has("state"), "Close the player side and reach a DOT on the same recipient"):
		return
	var dot := _trace_kind(closed, "damage_calculated").filter(func(row): return row["action_id"].is_empty())
	if _check(dot.size() == 1, "One actionless DOT resolves after both actions"):
		assert_eq(dot[0]["details"]["recipient"], BOSS)
		var formula: Dictionary = dot[0]["details"]
		var defense_only := floori(float(formula["base_damage"] * formula["multiplier_numerator"]) /
			float(formula["multiplier_denominator"]))
		assert_eq(formula["pending_damage"], defense_only, "The DOT uses its recipient's current defense tier")
		_assert_modifier(dot[0], "", "")


func test_action_power_mounted_after_first_write_changes_only_second_hit() -> void:
	var input := _prepare()
	if input == null:
		return
	var skill := Fixture.damage_skill("test_late_action_power", 2, 30)
	var temporary := BattlePowerDefinition.new()
	temporary.id = "test_late_vulnerability"
	temporary.display_name = "Delayed action vulnerability"
	temporary.ownership = "action"
	temporary.values = {"damage_taken_percent": 150}
	_equip(input.catalog, "striker", skill)
	_grant(input.catalog, _rule("test_mount_late_action_power", "health_lost", "source", [
		{"left": "event.skill", "compare": "eq", "right": skill.id},
		{"left": "event.index", "compare": "eq", "right": 1},
	], [Fixture.operation("apply_power", "event.recipient", {}, temporary)]))
	var session := _open(input)
	if session == null:
		return
	var outcome := session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, skill.id, BOSS)).to_dictionary()
	if not _check(outcome.has("state"), "Settle both hits with one late ActionPower"):
		return
	var reads := _trace_kind(outcome, "damage_formula_inputs")
	var mounts := _operations(outcome, "test_mount_late_action_power")
	var clears := _trace_kind(outcome, "action_power_cleared")
	if not _check(reads.size() == 2 and mounts.size() == 1 and clears.size() == 1, "Observe the two reads, mount and cleanup"):
		return
	assert_eq(_actual_damage(outcome), [10, 15])
	assert_true(reads[0]["sequence"] < mounts[0]["sequence"] and mounts[0]["sequence"] < reads[1]["sequence"])
	assert_eq(reads[0]["action_id"], reads[1]["action_id"])
	assert_true(reads[0]["details"]["modifiers"].is_empty())
	var modifiers: Array = reads[1]["details"]["modifiers"]
	if _check(modifiers.size() == 1, "Read the late ActionPower once in the second hit"):
		assert_eq(modifiers[0]["power_instance_id"], clears[0]["details"]["power_instance_id"])


func test_apply_power_reuses_the_same_poison_immunity_for_skill_and_reaction() -> void:
	var input := _prepare()
	if input == null:
		return
	var poison := BattlePowerDefinition.new()
	poison.id = "test_poison"
	poison.display_name = "Poison"
	poison.tags = PackedStringArray(["poison"])
	var immunity := load(REWRITE_FIXTURES + "poison_immunity.tres") as BattlePowerDefinition
	Fixture.give_power(input.catalog, input.catalog.unit("boss"), immunity)
	var skill := Fixture.damage_skill("test_poison_skill", 1, 30)
	skill.effects.append(Fixture.operation("apply_power", "action.selected_target", {}, poison))
	_equip(input.catalog, "striker", skill)
	_grant(input.catalog, _rule("test_poison_on_contact", "hit_confirmed", "source", [
		{"left": "event.skill", "compare": "eq", "right": skill.id},
	], [Fixture.operation("apply_power", "event.requested_target", {}, poison)]))
	var session := _open(input)
	if session == null:
		return
	var immune_instance := Fixture.starting_power(session.checkpoint()["units"][BOSS], immunity.id)
	var result := session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, skill.id, BOSS)).to_dictionary()
	if not _check(result.has("state"), "Resolve both poison attempts through the session"):
		return
	var operations := _trace_kind(result, "operation").filter(func(row): return row["details"]["operation"] == "apply_power")
	if not _check(operations.size() == 2, "The reaction and the skill each attempt one attachment"):
		return
	assert_eq(operations.map(func(row): return row["operation_source"]["kind"]), ["reaction", "skill"])
	for row: Dictionary in operations:
		assert_eq(row["details"]["outcome"], "skipped")
		assert_eq(row["details"]["reason"], "power_application_immune")
		var visits: Array = row.details.visits
		if not _check(visits.size() == 1 and visits[0].recipient == BOSS, "Inspect one actual application to the boss"):
			return
		var contributors: Array = visits[0].reads.power_immunity
		if _check(contributors.size() == 1, "Name the immunity providing the constraint"):
			assert_eq(contributors[0]["power_instance_id"], immune_instance["instance_id"])
			assert_eq(contributors[0]["power_definition"], immunity.id)
	assert_true(_facts(result, "power_changed").is_empty(), "Rejected attachments produce no Power write")


func test_dot_reads_live_attack_defense_and_vulnerability() -> void:
	var input := _prepare()
	if input == null:
		return
	var half_health := BattlePowerDefinition.new()
	half_health.id = "test_half_health_attack"
	half_health.display_name = "Half-health attack"
	half_health.values = {"attack_bonus": {"value": 10, "conditions": [
		{"left": "power.holder_hp_percent", "compare": "lte", "right": 50},
	]}}
	var defense := BattlePowerDefinition.new()
	defense.id = "test_bonus_defense"
	defense.display_name = "Defense bonus"
	defense.values = {"defense_bonus": 100}
	var vulnerability := load(REWRITE_FIXTURES + "vulnerability.tres") as BattlePowerDefinition
	for power: BattlePowerDefinition in [half_health, defense, vulnerability]:
		input.catalog.add_power(power)
	assert_eq(input.catalog.validation_error(), "")
	var run := Fixture.candidate(input.initial, input.catalog)
	var attacker: Dictionary = run.table["units"][STRIKER]
	var target: Dictionary = run.table["units"][BOSS]
	attacker["base_attack"] = 40
	attacker["max_hp"] = 200
	attacker["hp"] = 200
	target["base_defense"] = 100
	target["max_hp"] = 1000
	target["hp"] = 1000
	target["energy"] = 0
	Fixture.mount(run, STRIKER, STRIKER, half_health)
	Fixture.damage(run, DD_Request.new(STRIKER, BOSS, 150, 0, true, "formula_probe", 1))
	Fixture.damage(run, DD_Request.for_turn(STRIKER, BOSS, 150))
	attacker["hp"] = 100
	Fixture.mount(run, BOSS, BOSS, defense)
	Fixture.mount(run, BOSS, STRIKER, vulnerability)
	Fixture.damage(run, DD_Request.for_turn(STRIKER, BOSS, 150))
	var outcome := {"trace": run.input_record.trace, "facts": run.input_record.facts}
	var prepared := _trace_kind(outcome, "damage_inputs_prepared")
	var reads := _trace_kind(outcome, "damage_formula_inputs")
	if not _check(prepared.size() == 3 and reads.size() == 3, "Read each direct hit and DOT tick through both stages"):
		return
	assert_eq(prepared.map(func(row): return row["details"]["base_damage"]), [60, 60, 75])
	assert_eq(prepared.map(func(row): return row["details"]["effective_attack"]), [40, 40, 50])
	assert_eq(reads.map(func(row): return row["details"]["effective_defense"]), [100, 100, 200])
	assert_eq(reads.map(func(row): return row["details"]["modifiers"].size()), [0, 0, 1])
	assert_eq(_actual_damage(outcome), [30, 30, 37])
	var attack_contributions: Array = prepared[2]["details"]["attack_contributions"]
	if _check(attack_contributions.size() == 1, "The second tick reads the now-eligible attack Power"):
		assert_eq(attack_contributions[0]["power_definition"], half_health.id)
		assert_eq(attack_contributions[0]["value"], 10)


func test_damage_consumes_the_exact_attack_and_defense_power_instances() -> void:
	var input := _prepare()
	if input == null:
		return
	var bonus := BattlePowerDefinition.new()
	bonus.id = "test_one_hit_stat_bonus"
	bonus.display_name = "One-hit stat bonus"
	bonus.use_scope = "damage"
	bonus.uses = 1
	bonus.values = {Ctx_ReadAttributes.ATTACK_BONUS: 30, Ctx_ReadAttributes.DEFENSE_BONUS: 100}
	input.catalog.add_power(bonus)
	assert_eq(input.catalog.validation_error(), "")
	var run := Fixture.candidate(input.initial, input.catalog)
	run.table["units"][STRIKER]["base_attack"] = 40
	var target: Dictionary = run.table["units"][BOSS]
	target["base_defense"] = 0
	target["max_hp"] = 1000
	target["hp"] = 1000
	target["energy"] = 0
	var attack_power := Fixture.mount(run, STRIKER, STRIKER, bonus)
	var defense_power := Fixture.mount(run, BOSS, BOSS, bonus)
	Fixture.damage(run, DD_Request.new(STRIKER, BOSS, 100, 0, true, "formula_probe", 1))
	Fixture.damage(run, DD_Request.new(STRIKER, BOSS, 100, 0, true, "formula_probe", 2))
	var outcome := {"trace": run.input_record.trace, "facts": run.input_record.facts}
	var prepared := _trace_kind(outcome, "damage_inputs_prepared")
	var reads := _trace_kind(outcome, "damage_formula_inputs")
	var consumed := _trace_kind(outcome, "power_use_consumed")
	if not _check(prepared.size() == 2 and reads.size() == 2 and consumed.size() == 2,
			"Both Power instances consume exactly once across two damage requests"):
		return
	assert_eq(prepared.map(func(row): return row["details"]["effective_attack"]), [70, 40])
	assert_eq(reads.map(func(row): return row["details"]["effective_defense"]), [100, 0])
	assert_eq(prepared.map(func(row): return row["details"]["attack_contributions"].size()), [1, 0])
	assert_eq(reads.map(func(row): return row["details"]["defense_contributions"].size()), [1, 0])
	var instance_ids := consumed.map(func(row): return row["details"]["before"]["instance_id"])
	assert_true(instance_ids.has(attack_power["after"]["instance_id"]))
	assert_true(instance_ids.has(defense_power["after"]["instance_id"]))
	assert_eq(consumed.map(func(row): return row["damage_id"]), [prepared[0]["damage_id"], prepared[0]["damage_id"]])
	assert_eq(_actual_damage(outcome), [35, 40])


func test_enemy_start_dot_leaves_replacement_optional_before_the_first_action() -> void:
	var input := _prepare()
	if input == null:
		return
	input.catalog.unit("boss").hp = 1000
	Fixture.give_reaction(input.catalog, input.catalog.unit("guard"), _opening_tick("test_replacement_dot", "round_started", 10000))
	var session := _open(input)
	if session == null:
		return
	var opening := _finish_player_turn(session, input.catalog, BOSS)
	if not _check(opening.has("state"), "Close the player side into the queued enemy opening DOT"):
		return
	var waiting: Dictionary = opening["state"]
	assert_eq(waiting["phase"], "enemy")
	assert_eq(session.current_opportunity().replacement_choices, [GUARD])
	assert_eq(waiting["units"][GUARD]["hp"], 0)
	assert_eq(_event_count(opening, "round_started"), 1)
	assert_eq(_dot_hits(opening).size(), 1)
	var first := session.next_enemy_intent()
	assert_true(first != null and first.actor == BOSS, "The first enemy action is available while the reserve waits")
	var resumed := session.submit(BattleIntent.replacement(session.current_opportunity(), GUARD)).to_dictionary()
	if not _check(resumed.has("state"), "Choose the fallen seat before the first enemy action"):
		return
	assert_eq(resumed["state"]["round_id"], waiting["round_id"], "Resume the interrupted enemy Round")
	assert_true(RESERVE in resumed["state"]["allies"] and session.current_opportunity().replacement_choices.is_empty())
	assert_eq(_event_count(resumed, "round_started"), 0, "Re-entry never repeats Round Prepare")
	assert_true(_dot_hits(resumed).is_empty(), "The opening damage is already closed")
	var next := session.next_enemy_intent()
	assert_true(next != null and next.actor == BOSS, "Continue at the first enemy action")


func test_enemy_start_dot_reaches_terminal_before_opening_action_window() -> void:
	var input := _prepare()
	if input == null:
		return
	input.catalog.unit("boss").hp = 1000
	Fixture.give_reaction(input.catalog, input.catalog.unit("boss"), _opening_tick("test_terminal_dot", "round_started", 10000))
	var session := _open(input, {"e:left": 0, "e:right": 0})
	if session == null:
		return
	var terminal := _finish_player_turn(session, input.catalog, BOSS)
	if not _check(terminal.has("state"), "The final player expenditure publishes the terminal state caused by the DOT"):
		return
	var after: Dictionary = terminal["state"]
	assert_eq(after["phase"], "finished")
	assert_eq(after["winner"], "ally")
	assert_true(_trace_kind(terminal, "window_opened").is_empty(), "Terminal damage does not open an opportunity")
	assert_eq(_event_count(terminal, "round_started"), 1)
	assert_eq(_event_count(terminal, "round_ended"), 1, "Only the player's Round ends normally")
	var ticks := _dot_hits(terminal)
	var defeats := _facts(terminal, "unit_defeated")
	if _check(ticks.size() == 1 and defeats.size() == 1, "The terminal handoff follows one DOT and its defeat"):
		assert_eq(ticks[0]["damage_id"], defeats[0]["damage_id"])
		assert_eq(ticks[0]["recipient"], BOSS)
		assert_true(_trace_kind(terminal, "damage_finished").any(func(row):
			return row["damage_id"] == ticks[0]["damage_id"]), "The terminal damage still closes through Damage.Finish")
	assert_true(session.next_enemy_intent() == null and session.current_opportunity().actors.is_empty(),
		"The terminal Battle has no continuing action window")


func test_enemy_end_dot_allows_replacement_in_next_round_after_cycle_finish() -> void:
	var input := _prepare()
	if input == null:
		return
	for definition in input.catalog.units:
		definition.hp = 1000
	input.catalog.encounter = input.catalog.encounter.duplicate() as BattleEncounter
	input.catalog.encounter.setup = input.catalog.encounter.setup.duplicate() as BattleEncounterSetup
	input.catalog.encounter.setup.hp_overrides = {}
	Fixture.give_reaction(input.catalog, input.catalog.unit("guard"), _opening_tick("test_end_replacement_dot", "round_ended", 10000))
	var session := _open(input)
	if session == null or not _check(_finish_player_turn(session, input.catalog, BOSS).has("state"), "Reach the enemy action window"):
		return
	var next_round := {}
	for step in range(3):
		next_round = _complete_skill(session, session.next_enemy_intent())
		if not _check(next_round.has("state"), "Accept enemy action %d" % step):
			return
	assert_eq(session.current_opportunity().replacement_choices, [GUARD])
	assert_eq(next_round["state"]["round"], 3, "Proceed into the next ally Round with the reserve still waiting")
	assert_eq(_event_count(next_round, "round_ended"), 1)
	assert_eq(_event_count(next_round, "cycle_ended"), 1)
	assert_eq(_dot_hits(next_round).size(), 1)
	var resumed := session.submit(BattleIntent.replacement(session.current_opportunity(), GUARD)).to_dictionary()
	if not _check(resumed.has("state"), "Resume after the enemy turn's final effect"):
		return
	assert_true(_dot_hits(resumed).is_empty(), "Re-entry cannot replay the closing DOT")
	assert_eq(_event_count(resumed, "round_ended"), 0)
	assert_eq(_event_count(resumed, "cycle_ended"), 0)
	assert_eq(resumed["state"]["round"], 3)
	assert_eq(resumed["state"]["phase"], "player", "Open the next player Round")


func _verify_vulnerability_formula(result: Dictionary, application: Dictionary, first_effect_hit: int) -> void:
	var calculated := _trace_kind(result, "damage_calculated")
	var reads := _trace_kind(result, "damage_formula_inputs")
	var attached := _facts(result, "power_changed").filter(func(fact):
		return fact.get("after", {}).get("definition") == "probe_vulnerability")
	if not _check(reads.size() == 3 and calculated.size() == 3 and attached.size() == 1,
			"Correlate formula reads with one Power instance"):
		return
	var identity: String = attached[0]["power_instance_id"]
	assert_eq(application["damage_id"], calculated[0]["damage_id"], "Both timing variants attach from the first hit")
	assert_eq(attached[0]["target"], BOSS)
	assert_true(application["sequence"] < reads[first_effect_hit]["sequence"], "The first qualifying formula is read after the write")
	for index in range(calculated.size()):
		var effective := index >= first_effect_hit
		assert_eq(reads[index]["damage_id"], calculated[index]["damage_id"])
		assert_eq(reads[index]["details"]["share_id"], calculated[index]["details"]["share_id"])
		assert_true(reads[index]["sequence"] < calculated[index]["sequence"])
		var modifiers: Array = reads[index]["details"]["modifiers"]
		assert_eq(modifiers.map(func(row): return row["power_instance_id"]), [identity] if effective else [])
		_assert_modifier(calculated[index], identity if effective else "", STRIKER if effective else "")
	if first_effect_hit == 1:
		assert_true(application["sequence"] > reads[0]["sequence"], "The first hit has already read its inputs when the late Power is mounted")


func _assert_modifier(row: Dictionary, identity: String, source: String, expected_after := 15) -> void:
	var modifiers: Array = row["details"]["modifiers"]
	if identity.is_empty():
		assert_true(modifiers.is_empty(), "No vulnerability enters this damage formula")
	elif _check(modifiers.size() == 1, "Exactly one modifier enters this damage formula"):
		assert_eq(modifiers[0]["power_instance_id"], identity)
		assert_eq(modifiers[0]["power_source"], source)
		assert_eq(modifiers[0]["before"], 10)
		assert_eq(modifiers[0]["after"], expected_after)


func _opening_tick(id: String, event: String, power_percent: int) -> BattleEventReaction:
	return _rule(id, event, "field", [{"left": "event.side", "compare": "eq", "right": "enemy"}],
		[Fixture.operation("request_damage", "power.holder", {"source": "power.source", "power_percent": power_percent})])


func _equip(catalog: BattleCatalog, unit_id: String, skill: BattleSkill) -> void:
	Fixture.equip(catalog, catalog.unit(unit_id), skill)


func _dot_hits(result: Dictionary) -> Array:
	return _facts(result, "hit").filter(func(row): return not row["confirms_hit"])


func _event_count(result: Dictionary, event: String) -> int:
	return _trace_kind(result, "event").filter(func(row): return row["event"] == event).size()


func _vulnerability_trial(event: String, use_scope: String) -> Dictionary:
	var input := _prepare()
	if input == null:
		return {}
	var power := BattlePowerDefinition.new()
	power.id = "probe_vulnerability"
	power.display_name = "Test vulnerability"
	power.use_scope = use_scope
	power.uses = 0 if use_scope == "none" else 1
	power.values = {Hook_DamageTaken.TAKEN_PERCENT: 150}
	_grant_probe(input.catalog, event, power)
	var session := _open(input)
	return {} if session == null else session.submit(BattleIntent.action(session.current_opportunity(), STRIKER, PROBE_SKILL, BOSS)).to_dictionary()


func _grant_probe(catalog: BattleCatalog, event: String, power: BattlePowerDefinition) -> void:
	var target_selector := "event.requested_target" if event == "hit_confirmed" else "event.recipient"
	var rule := _rule("probe_apply", event, "source", [
		{"left": "event.skill", "compare": "eq", "right": PROBE_SKILL},
		{"left": "event.index", "compare": "eq", "right": 1},
	], [Fixture.operation("apply_power", target_selector, {}, power)])
	var probe := Fixture.damage_skill(PROBE_SKILL, 3, 30)
	_grant(catalog, rule)
	Fixture.equip(catalog, catalog.unit("striker"), probe)


func _grant(catalog: BattleCatalog, rule: BattleEventReaction) -> void:
	Fixture.give_reaction(catalog, catalog.unit("striker"), rule)


func _rule(id: String, event: String, scope: String, conditions: Array[Dictionary],
		operations: Array[BattleOperationSpec]) -> BattleEventReaction:
	return Fixture.reaction(id, event, scope, conditions, operations)


func _prepare() -> BattleEntry:
	var defaults := load(STARTER_PATH) as NewGameDefaults
	var paths := defaults.party.map(func(character: CharacterDefinition): return character.resource_path)
	var prepared := BattlePrepareRoom.prepare("combat_timeline_test", ENCOUNTER_PATH, {"party": paths})
	var error: String = prepared["error"]
	if not _check(error.is_empty(), "Prepare normal room inputs: %s" % error):
		return null
	var entry: BattleEntry = prepared["entry"]
	entry.catalog.unit("striker").base_attack = 100
	return entry


func _open(input: BattleEntry, hp: Dictionary = {}) -> BattleSession:
	var prepared := BattleBuildInitialState.build(input.party, "combat-timeline-test", input.catalog, input.modifiers)
	var error: String = prepared["error"]
	if not _check(error.is_empty(), "Validate timeline fixture: %s" % error):
		return null
	var initial: Dictionary = prepared["state"]
	for unit_id in hp:
		initial["units"][unit_id]["hp"] = hp[unit_id]
	var session := BattleSession.new(initial, input.catalog)
	return session if _check(session.begin().to_dictionary().has("state"), "Start the battle session") else null


func _finish_player_turn(session: BattleSession, catalog: BattleCatalog, target: String) -> Dictionary:
	var result := {}
	var window := session.current_opportunity()
	if window.kind == "playback":
		result = session.complete_playback(window.playback_id).to_dictionary()
		if result.has("error"):
			return result
	var units: Dictionary = session.checkpoint()["units"]
	for actor: String in session.current_opportunity().actors:
		var skill_id := catalog.unit(units[actor]["definition"]).skill_id("skill_1")
		result = _complete_skill(session, BattleIntent.action(session.current_opportunity(), actor, skill_id, target))
		if result.has("error"):
			return result
	return result


func _complete_skill(session: BattleSession, intent: BattleIntent) -> Dictionary:
	var update := session.submit(intent)
	return update.to_dictionary() if not update.error.is_empty() else session.complete_playback(update.window.playback_id).to_dictionary()


func _facts(outcome: Dictionary, kind: String) -> Array:
	return outcome["facts"].filter(func(fact): return fact["kind"] == kind)


func _actual_damage(outcome: Dictionary) -> Array:
	return _facts(outcome, "hit").map(func(fact): return fact["actual_damage"])


func _trace_kind(outcome: Dictionary, kind: String) -> Array:
	return outcome["trace"].filter(func(entry): return entry["kind"] == kind)


func _operations(outcome: Dictionary, rule_id: String) -> Array:
	return _trace_kind(outcome, "operation").filter(func(entry): return entry["operation_source"].get("reaction_id") == rule_id)


func _check(passed: bool, description: String) -> bool:
	assert_true(passed, description)
	return passed
