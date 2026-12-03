extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 4] Verify event admission, resource timing and independent response limits
## @GenChain: [Normal room content and isolated responses] -> (validate a phase and resolve action damage or DOT) -> [Load results and reactions scoped by Power instance]
## @GenUnit: Return: Assertions for identity, permissions and ordered operation outcomes
## @Invariant: Authority: Phase response regression | LegalPath: Use the shared catalog and damage pipeline | Never: Mutate production resources or World saves
## @TestTier: silver
## @TestBasis: BattleRoom 解析器重写方案.md

const Fixture := preload("res://tests/support/battle_test_content.gd")
const DEFAULTS := "res://10_Content/NewGame/defaults.tres"
const ENCOUNTER := "res://10_Content/Battle/Encounters/regular.tres"
const STRIKER := "a:striker"
const BOSS := "e:boss"


func test_round_start_rejects_action_power_at_load() -> void:
	var input := _prepare()
	if input == null:
		return
	var target := _power("test_round_target")
	var response := Fixture.reaction("apply_on_round", "round_started", "field", [],
		[Fixture.operation("apply_power", "power.holder", {}, target)])
	var power := _power("test_round_response", [response])
	input.catalog.add_power(power)
	assert_eq(input.catalog.validation_error(), "", "A round event can mount a unit Power")
	target.ownership = "action"
	var error := input.catalog.validation_error()
	assert_true("test_round_response / apply_on_round" in error and "round_started" in error
		and "ActionPower" in error, "Load rejects the missing action context: %s" % error)


func test_health_lost_checks_action_power_context_per_operation() -> void:
	var input := _prepare()
	if input == null:
		return
	var temporary := _power("test_only_this_action")
	temporary.ownership = "action"
	var response := Fixture.reaction("after_damage_probe", "health_lost", "target", [], [
		Fixture.operation("apply_power", "power.holder", {}, temporary),
		Fixture.operation("change_energy", "power.holder", {"amount": 1}),
	])
	var power := _power("test_after_damage", [response])
	input.catalog.add_power(power)
	assert_eq(input.catalog.validation_error(), "", "A damage event may have an action to attach to")
	var run := Fixture.candidate(input.initial, input.catalog)
	var boss: Dictionary = run.table["units"][BOSS]
	boss["energy"] = 0
	Fixture.mount(run, BOSS, BOSS, power)
	run.begin_action({"kind": "player", "actor": STRIKER, "skill": "probe", "selected_target": BOSS})
	Fixture.damage(run, DD_Request.new(STRIKER, BOSS, 12, 0, true, "probe", 1, BOSS))
	assert_eq(run.action.powers.size(), 1, "ApplyPower attaches to the current action")
	assert_eq(boss["energy"], 1, "The following operation writes after attachment")
	run.end_action()
	var dot := DD_Request.for_turn(STRIKER, BOSS, 12)
	run.requests.enqueue_turn_damage(run, "action_power_probe", dot)
	for request in run.requests.take_turn_damage_batch(run, "action_power_probe"):
		Fixture.damage(run, request)
	var operations := _rows(run, "operation", "after_damage_probe")
	assert_eq(operations.size(), 4, "Both responses run both operations")
	if operations.size() != 4:
		return
	var outcomes := operations.map(func(row): return row["details"]["outcome"])
	assert_eq(outcomes, ["write", "write", "skipped", "write"])
	assert_eq(operations[2]["details"]["reason"], "action_scope_unavailable")
	assert_eq(operations[2]["action_id"], "")
	assert_eq(operations[2]["request_id"], dot.request_id)
	assert_eq(operations[2]["event_id"], operations[3]["event_id"])
	assert_eq(operations[2]["operation_source"]["operation_index"], 0)
	assert_eq(operations[3]["operation_source"]["operation_index"], 1)
	assert_eq(boss["energy"], 2, "A skipped attachment does not suppress later operations")


func test_turn_damage_accepts_only_hp_damage() -> void:
	var input := _prepare()
	if input == null:
		return
	var operation := Fixture.operation("request_damage", "power.holder", {
		"source": "power.source", "power_percent": 100, "pose_damage": 10})
	var valid_unit := Ctx_ConditionEvaluator.unit_is_valid.bind([])
	var valid_value := Ctx_ConditionEvaluator.value_is_valid.bind([])
	assert_false(Validate_Operation.parameters_are_valid(operation, valid_unit, valid_value), "Turn damage cannot be authored with pose damage")
	operation.arguments.erase("pose_damage")
	assert_true(Validate_Operation.parameters_are_valid(operation, valid_unit, valid_value))
	var run := Fixture.candidate(input.initial, input.catalog)
	var boss: Dictionary = run.table["units"][BOSS]
	boss["energy"] = 25
	boss["charge"] = 50
	var hp_before: int = boss["hp"]
	var effect := Ctx_BindEffect.from_response(run, operation, {}, {"holder": BOSS, "source": STRIKER, "layers": 1},
		{}, "hp_only_turn_damage")
	var queued := FlowManager_EffectSeries.execute(run, effect)
	assert_eq(queued["outcome"], "request")
	var requests := run.requests.take_turn_damage_batch(run, "hp_only_turn_damage")
	assert_eq(requests.size(), 1)
	if requests.size() != 1:
		return
	Fixture.damage(run, requests[0])
	assert_true(boss["hp"] < hp_before, "The tick uses the shared HP damage pipeline")
	assert_eq(boss["energy"], 25)
	assert_eq(boss["charge"], 50, "Without actual energy loss the tick grants no charge")
	var calculation := run.input_record.trace.filter(func(row): return row["kind"] == "damage_calculated")
	assert_eq(calculation.size(), 1)
	if calculation.size() == 1:
		assert_eq(calculation[0]["details"]["remaining_energy"], 25)
		assert_eq(calculation[0]["details"]["multiplier_numerator"], 1, "Use the recipient's current energy bracket")


func test_readonly_health_loss_rejects_an_attempt_to_edit_applied_damage() -> void:
	var entry := _prepare()
	if entry == null:
		return
	var response := Fixture.reaction("change_past", "health_lost", "target", [],
		[Fixture.operation("scale_damage", "", {"percent": 50})])
	var power := _power("late_multiplier", [response])
	entry.catalog.add_power(power)
	assert_true("操作在该时点不可用" in entry.catalog.validation_error(),
		"Damage modifiers are read by the formula before it publishes actual loss")


func test_condition_fields_and_operation_targets_have_distinct_bindings() -> void:
	var response := Fixture.reaction("check_actor", "energy_changed", "target",
		[{"left": "event.actor", "compare": "eq", "right": "power.holder"}],
		[Fixture.operation("change_energy", "action.actor", {"amount": -1})])
	assert_eq(Validate_PowerResponse.validation_error(response), "")
	for path in ["action.actor", "action.unknown", "event.target"]:
		response.conditions[0]["left"] = path
		assert_false(Validate_PowerResponse.validation_error(response).is_empty(), "%s needs a readable fact field" % path)


func test_local_reaction_ids_are_scoped_to_the_power_and_its_instance() -> void:
	var input := _prepare()
	if input == null:
		return
	var response := Fixture.reaction("shared_local_id", "health_lost", "target", [],
		[Fixture.operation("change_energy", "power.holder", {"amount": 1})])
	response.once_per = "action"
	var first := _power("test_reaction_first", [response])
	first.per_source = true
	var second := _power("test_reaction_second", [response])
	input.catalog.add_power(first)
	input.catalog.add_power(second)
	assert_eq(input.catalog.validation_error(), "", "Two Powers may share the same local response ID")
	first.reactions.append(response)
	assert_true("本地 ID 重复" in input.catalog.validation_error(), "A single Power requires distinct local IDs")
	first.reactions.pop_back()
	var run := Fixture.candidate(input.initial, input.catalog)
	run.table["units"][BOSS]["energy"] = 0
	Fixture.mount(run, BOSS, STRIKER, first)
	Fixture.mount(run, BOSS, BOSS, first)
	Fixture.mount(run, BOSS, BOSS, second)
	run.begin_action({"kind": "player", "actor": STRIKER, "skill": "probe", "selected_target": BOSS})
	for index in [1, 2]:
		Fixture.damage(run, DD_Request.new(STRIKER, BOSS, 12, 0, true, "probe", index, BOSS))
	var operations := _rows(run, "operation", response.id)
	var limited := _rows(run, "reaction_ineligible", response.id)
	assert_eq(operations.size(), 3, "One execution for each actual Power instance")
	assert_eq(limited.size(), 3, "The same action limits all three independently on the second hit")
	if operations.size() != 3 or limited.size() != 3:
		return
	var sources := operations.map(func(row): return row["operation_source"])
	assert_eq(sources.map(func(origin): return origin["power_id"]), [first.id, first.id, second.id])
	assert_eq(sources.map(func(origin): return origin["holder"]), [BOSS, BOSS, BOSS])
	assert_eq(sources.map(func(origin): return origin["source"]), [STRIKER, BOSS, BOSS])
	var instance_ids := sources.map(func(origin): return origin["power_instance_id"])
	assert_ne(instance_ids[0], instance_ids[1], "Two sources mounted separate instances of the same Power")
	assert_eq(limited.map(func(row): return row["details"]["power_instance_id"]), instance_ids)
	assert_eq(limited.map(func(row): return row["details"]["reason"]),
		["trigger_limit_reached", "trigger_limit_reached", "trigger_limit_reached"])


func test_default_reapplication_resets_resources_and_protects_the_new_instance() -> void:
	var input := _prepare()
	if input == null:
		return
	var power := _power("test_replace_defaults")
	power.initial_count = 2
	power.max_count = 3
	power.max_layers = 3
	power.use_scope = "damage"
	power.uses = 2
	power.duration_clock = "turn_finish"
	power.duration = 2
	var run := Fixture.candidate(input.initial, input.catalog)
	var original := Fixture.mount(run, BOSS, STRIKER, power)
	var power_key: String = original["key"]
	var old: Dictionary = original["after"]
	var loss := {"power_key": power_key, "power_instance_id": old["instance_id"]}
	var holder: Dictionary = run.table["units"][BOSS]
	var count_down := Fixture.operation("change_count", "", {"amount": -1})
	assert_eq(FlowManager_EffectSeries.execute(run, Ctx_BindEffect.from_response(run, count_down, {}, old, {}, "fixture")).outcome, "write")
	assert_true(Resolve_ConsumePower.consume_damage_use(run, holder, loss, "fixture"))
	var due := Resolve_PowerClock.capture(run, [BOSS], "turn_finish")
	FlowManager_PowerLifecycle.tick(run, due, "fixture")
	var refreshed := Fixture.mount(run, BOSS, BOSS, power)
	assert_eq(refreshed["before"]["count"], 1)
	assert_eq(refreshed["before"]["remaining_uses"], 1)
	assert_eq(refreshed["before"]["remaining_duration"], 1)
	assert_eq(refreshed["key"], power_key)
	assert_eq(holder["powers"].size(), 1)
	assert_ne(refreshed["after"]["instance_id"], old["instance_id"])
	assert_eq(refreshed["after"]["source"], BOSS)
	assert_eq(refreshed["after"]["layers"], 1, "Extra capacity does not enable stacking")
	assert_eq(refreshed["after"]["count"], 2)
	assert_eq(refreshed["after"]["remaining_uses"], 2)
	assert_eq(refreshed["after"]["remaining_duration"], 2)
	assert_eq(FlowManager_EffectSeries.execute(run, Ctx_BindEffect.from_response(run, count_down, {}, old, {}, "fixture")).reason, "power_no_longer_active")
	assert_false(Resolve_ConsumePower.consume_damage_use(run, holder, loss, "fixture"))
	FlowManager_PowerLifecycle.tick(run, due, "fixture")
	assert_eq(holder["powers"][power_key], refreshed["after"], "Old lookups cannot change the replacement")


func test_refresh_preserves_personal_trigger_limit_and_discards_the_old_callback() -> void:
	var input := _prepare()
	if input == null:
		return
	var limited := Fixture.reaction("test_once_per_current_turn", "health_lost", "target", [],
		[Fixture.operation("change_energy", "power.holder", {"amount": 1})])
	limited.once_per = "turn"
	var power := _power("test_limited_power", [limited])
	var refresh := Fixture.reaction("test_refresh_after_first_hit", "health_lost", "source",
		[{"left": "event.index", "compare": "eq", "right": 2}],
		[Fixture.operation("apply_power", "event.recipient", {}, power)])
	refresh.priority = limited.priority - 1
	var refresher := _power("test_prior_refresh", [refresh])
	input.catalog.add_power(power)
	input.catalog.add_power(refresher)
	assert_eq(input.catalog.validation_error(), "")
	var run := Fixture.candidate(input.initial, input.catalog)
	BattleRoundState.begin_round(run.table)
	run.table["units"][STRIKER]["base_attack"] = 100
	run.table["units"][BOSS].merge({"hp": 200, "max_hp": 200, "energy": 0, "base_defense": 0}, true)
	BattleTurnState.schedule_regular(run.table, STRIKER)
	BattleTurnState.activate_actor(run.table, STRIKER)
	var original := Fixture.mount(run, BOSS, BOSS, power)
	Fixture.mount(run, STRIKER, STRIKER, refresher)
	var action := {"kind": "player", "actor": STRIKER, "skill": "probe", "selected_target": BOSS}
	run.begin_action(action)
	for index in [1, 2, 3]:
		Fixture.damage(run, DD_Request.new(STRIKER, BOSS, 10, 0, true, "probe", index, BOSS))
	var refreshed: Dictionary = run.table["units"][BOSS]["powers"][original["key"]]
	var rejected := _rows(run, "reaction_ineligible", limited.id)
	assert_eq(_rows(run, "operation", limited.id).size(), 1)
	assert_eq(rejected.map(func(row): return row["details"]["reason"]),
		["power_no_longer_active", "trigger_limit_reached"])
	assert_eq(rejected.map(func(row): return row["details"]["power_instance_id"]),
		[original["after"]["instance_id"], refreshed["instance_id"]])
	run.end_action()
	BattleTurnState.schedule_regular(run.table, STRIKER)
	run.begin_action(action)
	Fixture.damage(run, DD_Request.new(STRIKER, BOSS, 10, 0, true, "probe", 1, BOSS))
	var accepted := _rows(run, "operation", limited.id)
	assert_eq(accepted.size(), 2, "The added personal Turn has its own trigger limit")
	if accepted.size() == 2:
		assert_ne(accepted[0]["turn_id"], accepted[1]["turn_id"])
		assert_eq(accepted[1]["operation_source"]["power_instance_id"], refreshed["instance_id"])


func _prepare() -> BattleEntry:
	var defaults := load(DEFAULTS) as NewGameDefaults
	var paths := defaults.party.map(func(character: CharacterDefinition): return character.resource_path)
	var prepared := BattlePrepareRoom.prepare("reaction_contract", ENCOUNTER, {"party": paths})
	var error: String = prepared["error"]
	assert_eq(error, "", "Load one normal battle: %s" % error)
	return prepared["entry"]


func _power(id: String, reactions: Array[BattleEventReaction] = []) -> BattlePowerDefinition:
	var result := BattlePowerDefinition.new()
	result.id = id
	result.display_name = id
	result.reactions = reactions
	return result


func _rows(run: BattleCandidate, kind: String, reaction_id: String) -> Array[Dictionary]:
	return run.input_record.trace.filter(func(row):
		var origin: Dictionary = row["operation_source"]
		return row["kind"] == kind and origin.get("reaction_id", row["details"].get("reaction_id")) == reaction_id)
