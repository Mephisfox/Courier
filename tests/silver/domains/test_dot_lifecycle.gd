extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 3] Verify Power refresh, per-source layers and expiry order at turn and round boundaries
## @GenChain: [Room-local Power definitions and candidate mounts] -> (settle personal and faction boundaries) -> [Instance and clock assertions]
## @GenUnit: Return: Assertions for per-source layers, expiry and refresh protection
## @Invariant: Authority: Power lifetime regressions | LegalPath: Use the normal catalog, Prepare stage and damage pipeline | Never: Mutate shared Content or World saves
## @TestTier: silver
## @TestBasis: 战斗玩法讨论记录.md#power

const Fixture := preload("res://tests/support/battle_test_content.gd")
const DEFAULTS := "res://10_Content/NewGame/defaults.tres"
const ENCOUNTER := "res://10_Content/Battle/Encounters/regular.tres"
const STRIKER := "a:striker"
const GUARD := "a:guard"
const BOSS := "e:boss"


func test_poison_stacks_share_one_clock_per_source() -> void:
	var run := _candidate()
	if run == null:
		return
	var poison := _poison(run)
	Fixture.mount(run, BOSS, STRIKER, poison)
	var stacked: Dictionary = Fixture.mount(run, BOSS, STRIKER, poison).after
	var capped: Dictionary = Fixture.mount(run, BOSS, STRIKER, poison).after
	var second: Dictionary = Fixture.mount(run, BOSS, GUARD, poison).after
	var powers: Dictionary = run.table.units[BOSS].powers
	assert_eq(powers.size(), 2)
	assert_eq(stacked.layers, 2)
	assert_eq(capped.layers, 2)
	assert_eq(second.layers, 1)
	BattleTurnState.start_inserted(run.table, BOSS)
	Progress_Turn.open(run)
	assert_eq(powers[capped.power_key].remaining_duration, 2)
	assert_eq(powers[second.power_key].remaining_duration, 2)
	run.table.insert_turns.pop_back()
	_regular_prepare(run)
	assert_eq(run.failure, "")
	assert_eq(powers[capped.power_key].remaining_duration, 1)
	assert_eq(powers[second.power_key].remaining_duration, 1)
	_regular_prepare(run)
	assert_true(powers.is_empty())


func test_reapply_adds_configured_layers_and_refreshes_at_cap() -> void:
	var run := _candidate()
	if run == null:
		return
	var poison := _poison(run)
	poison.max_layers = 4
	poison.layers_per_reapply = 2
	assert_eq(run.catalog.validation_error(), "")
	var first: Dictionary = Fixture.mount(run, BOSS, STRIKER, poison).after
	assert_eq(first.layers, 1)
	var stacked: Dictionary = Fixture.mount(run, BOSS, STRIKER, poison).after
	assert_eq(stacked.layers, 3)
	var capped: Dictionary = Fixture.mount(run, BOSS, STRIKER, poison).after
	assert_eq(capped.layers, 4)
	_regular_prepare(run)
	assert_eq(run.table.units[BOSS].powers[capped.power_key].remaining_duration, 1)
	var refreshed: Dictionary = Fixture.mount(run, BOSS, STRIKER, poison).after
	assert_eq(refreshed.layers, 4)
	assert_eq(refreshed.remaining_duration, 2)


func test_prepare_refresh_preserves_new_instance_and_duration() -> void:
	var run := _candidate()
	if run == null:
		return
	var poison := _poison(run)
	var previous: Dictionary = Fixture.mount(run, BOSS, BOSS, poison).after
	_mount_on_prepare(run, poison, BOSS)
	_regular_prepare(run)
	var powers: Dictionary = run.table.units[BOSS].powers
	var refreshed: Dictionary = powers[previous.power_key]
	assert_ne(refreshed.instance_id, previous.instance_id)
	assert_eq(refreshed.layers, 2)
	assert_eq(refreshed.remaining_duration, 2)
	_regular_prepare(run)
	assert_eq(run.failure, "")
	assert_eq(powers[previous.power_key].remaining_duration, 1)


func test_duration_only_power_replaces_same_name_and_resets_clock() -> void:
	var run := _candidate()
	var power := BattlePowerDefinition.new()
	power.id = "short_guard"
	power.display_name = power.id
	power.duration_clock = "turn_prepare"
	power.duration = 2
	var first: Dictionary = Fixture.mount(run, BOSS, STRIKER, power).after
	_regular_prepare(run)
	assert_eq(run.table.units[BOSS].powers[first.power_key].remaining_duration, 1)
	var second: Dictionary = Fixture.mount(run, BOSS, GUARD, power).after
	assert_eq(run.table.units[BOSS].powers.size(), 1)
	assert_eq(second.power_key, first.power_key)
	assert_ne(second.instance_id, first.instance_id)
	assert_eq(second.remaining_duration, 2)


func test_round_finish_expires_after_its_faction_response() -> void:
	var run := _candidate()
	var power := BattlePowerDefinition.new()
	power.id = "round_finish_recovery"
	power.display_name = "轮末回精"
	power.duration_clock = "round_finish"
	power.duration = 1
	power.operations = [Fixture.on_event("recovery", "round_ended", "field",
		[{"left": "event.side", "compare": "eq", "right": "power.holder_side"}],
		Fixture.operation("change_energy", "power.holder", {"amount": 4}))]
	var installed := Fixture.mount(run, BOSS, BOSS, power)
	assert_eq(run.catalog.validation_error(), "")
	var round_number: int = run.table.round
	var boss: Dictionary = run.table.units[BOSS]
	BattleResolution.boundary(run, BD_Boundary.round_started(round_number, "enemy", false))
	BattleResolution.boundary(run, BD_Boundary.round_ended(round_number, "ally"))
	assert_true(boss.powers.has(installed.key))
	assert_eq(boss.energy, 0)
	BattleResolution.boundary(run, BD_Boundary.round_ended(round_number, "enemy"))
	assert_eq(run.failure, "")
	assert_eq(boss.energy, 4, "Round Finish response must settle before the instance expires")
	assert_false(boss.powers.has(installed.key))


func test_expiry_reward_only_runs_for_the_clock() -> void:
	var power := Fixture.event_power("expiry_reward", "power_expired", "expired_instance", [], [
		Fixture.operation("change_energy", "power.holder", {"amount": 4})])
	power.duration_clock = "turn_prepare"
	power.duration = 1
	power.initial_layers = 2
	power.max_layers = 2
	for reason: String in ["clock", "layers", "skill_cost"]:
		var run := _candidate()
		var instance: Dictionary = Fixture.mount(run, BOSS, BOSS, power).after
		assert_eq(run.catalog.validation_error(), "")
		var start := run.input_record.facts.size()
		match reason:
			"layers":
				var spend := {"holder": BOSS, "power_key": instance.power_key, "power_ownership": "unit",
					"power_instance_id": instance.instance_id, "spend_layers": 1}
				assert_eq(Resolve_ConsumePower.spend_layer(run, spend, "response", {}),
					{"layers_before": 2, "layers_after": 1})
				assert_eq(Resolve_ConsumePower.spend_layer(run, spend, "response", {}),
					{"layers_before": 1, "layers_after": 0})
			"skill_cost":
				run.begin_action({"kind": "enemy", "actor": BOSS, "selected_target": STRIKER, "skill": "probe"})
				assert_true(Resolve_ConsumePower.pay_skill_cost(run, BOSS, instance.power_key, instance.instance_id, "action_start"))
				var payment: Dictionary = run.input_record.facts.back()
				assert_eq([payment.reason, payment.action_id, payment.skill, payment.before.layers],
					["skill_cost", run.action.id, "probe", 2])
				run.end_action()
		_regular_prepare(run)
		assert_eq(run.failure, "")
		assert_true(run.table.units[BOSS].powers.is_empty())
		var removals := run.input_record.facts.slice(start).filter(func(f):
			return f.get("power_instance_id") == instance.instance_id and f.get("after") == {})
		assert_eq(removals.map(func(f): return f.kind), ["power_expired" if reason == "clock" else "power_changed"])
		assert_eq(run.table.units[BOSS].energy, 4 if reason == "clock" else 0)


func test_detach_protects_refreshed_identity_and_returns_an_independent_snapshot() -> void:
	var run := _candidate()
	var power := _poison(run)
	var first: Dictionary = Fixture.mount(run, BOSS, BOSS, power).after
	var second: Dictionary = Fixture.mount(run, BOSS, BOSS, power).after
	var live: Dictionary = run.table.units[BOSS].powers[second.power_key]
	live.triggers["probe"] = {"count": 1}
	run.begin_action({"kind": "enemy", "actor": BOSS, "selected_target": STRIKER, "skill": "probe"})
	var initial_facts := run.input_record.facts.size()
	assert_false(Resolve_ConsumePower.pay_skill_cost(run, BOSS, first.power_key, first.instance_id, "action_start"))
	assert_true(BattlePowerInstance.detach(run, "unit", BOSS, first.power_key, first.instance_id).is_empty())
	assert_eq(run.table.units[BOSS].powers[second.power_key].instance_id, second.instance_id)
	var snapshot := BattlePowerInstance.detach(run, "unit", BOSS, second.power_key, second.instance_id)
	live.triggers.probe.count = 99
	assert_eq(snapshot.triggers.probe.count, 1)
	assert_true(BattlePowerInstance.detach(run, "unit", BOSS, second.power_key, second.instance_id).is_empty())
	assert_eq(run.input_record.facts.size(), initial_facts)


func test_action_scope_cleanup_keeps_only_the_remaining_action_mounts_in_its_trace() -> void:
	var run := _candidate()
	var power := BattlePowerDefinition.new()
	power.id = "action_marker"
	power.display_name = power.id
	power.mount_location = "action"
	run.begin_action({"kind": "enemy", "actor": BOSS, "selected_target": STRIKER, "skill": "probe"})
	var self_mount: Dictionary = Fixture.mount(run, BOSS, BOSS, power).after
	var other_mount: Dictionary = Fixture.mount(run, STRIKER, BOSS, power).after
	assert_true(BattlePowerInstance.detach(run, "action", STRIKER, self_mount.power_key, self_mount.instance_id).is_empty())
	assert_true(BattlePowerInstance.detach(run, "unit", BOSS, self_mount.power_key, self_mount.instance_id).is_empty())
	var spend := {"holder": BOSS, "power_key": self_mount.power_key, "power_ownership": "action",
		"power_instance_id": self_mount.instance_id, "spend_layers": 1}
	assert_eq(Resolve_ConsumePower.spend_layer(run, spend, "response", {}), {"layers_before": 1, "layers_after": 0})
	Resolve_ActionPowers.retire(run, run.action, "action_finish")
	assert_true(run.action.powers.is_empty())
	var cleared := run.input_record.trace.filter(func(row): return row.kind == "action_power_cleared")
	assert_eq(cleared.map(func(row): return row.details.power_instance_id), [other_mount.instance_id])


func _candidate() -> BattleCandidate:
	var defaults := load(DEFAULTS) as NewGameDefaults
	var paths := defaults.party.map(func(character: CharacterDefinition): return character.resource_path)
	var prepared := BattlePrepareRoom.prepare("dot_lifecycle", ENCOUNTER, {"party": paths})
	assert_eq(prepared["error"], "", "Load a normal room for the DoT probes")
	var entry := prepared["entry"] as BattleEntry
	if entry == null:
		return null
	var run := Fixture.candidate(entry.initial, entry.catalog)
	BattleRoundState.begin_round(run.table)
	BattleRoundState.begin_round(run.table)
	run.table["units"][STRIKER]["base_attack"] = 100
	run.table["units"][BOSS].merge({"hp": 500, "max_hp": 500, "energy": 0, "base_defense": 0}, true)
	return run


func _poison(run: BattleCandidate) -> BattlePowerDefinition:
	var poison := load("res://tests/fixtures/energy_power/poison.tres").duplicate(true) as BattlePowerDefinition
	poison.id = "test_lifecycle_poison"
	poison.max_layers = 2
	run.catalog.add_power(poison)
	return poison


func _mount_on_prepare(run: BattleCandidate, poison: BattlePowerDefinition, responder := STRIKER) -> void:
	var mount := Fixture.on_event("test_lifecycle_mount", "turn_started", "field",
		[{"left": "event.actor", "compare": "eq", "right": BOSS}],
		Fixture.operation("apply_power", "event.actor", {}, poison))
	mount.once_per = "round"
	var rule := BattlePowerDefinition.new()
	rule.id = "test_lifecycle_application"
	rule.display_name = "Prepare application"
	rule.operations = [mount]
	run.catalog.add_power(rule)
	assert_eq(run.catalog.validation_error(), "")
	Fixture.mount(run, responder, STRIKER, rule)


func _regular_prepare(run: BattleCandidate) -> void:
	BattleTurnState.schedule_regular(run.table, BOSS)
	BattleTurnState.activate_actor(run.table, BOSS)
	Progress_Turn.open(run)
