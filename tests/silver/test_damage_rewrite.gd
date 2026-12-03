extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 2] Verify formula adoption, batch visibility and the origin of immediate and deferred damage
## @GenChain: [Loaded catalog and Power mounts] -> (resolve damage, healing and synchronous responses) -> [Exact costs, causal identities and observation order]
## @GenUnit: Return: Flat GUT assertions for priority, nonlethal eligibility and observation
## @Invariant: Authority: Survival semantics under competing contributions | LegalPath: Use production damage and catalog paths | Never: Consume an unselected instance
## @TestTier: silver
## @TestBasis: BattleRoom 解析器重写方案.md

const PRIMARY := preload("res://tests/fixtures/combat_rewrite/second_wind.tres")
const SECONDARY := preload("res://tests/fixtures/combat_rewrite/last_stand.tres")
const RECIPIENT := "a:striker"
const ENEMY := "e:boss"
const Fixture := preload("res://tests/support/battle_test_content.gd")


func test_survival_only_spends_winning_instance_before_result_response() -> void:
	var observer := BattlePowerDefinition.new()
	observer.id = "observe_survived_loss"
	observer.display_name = "濒危回精"
	observer.reactions = [Fixture.reaction("recover_at_one_hp", "health_lost", "target",
		[{"left": "power.holder_hp", "compare": "eq", "right": 1}],
		[Fixture.operation("change_energy", "power.holder", {"amount": 4})])]
	var run := _candidate([SECONDARY, PRIMARY, observer])
	if run == null:
		return
	var target: Dictionary = run.table["units"][RECIPIENT]
	target["hp"] = 10
	target["base_defense"] = 0
	target["energy"] = 0
	run.table["units"][ENEMY]["base_attack"] = 100
	var low := Fixture.mount(run, RECIPIENT, RECIPIENT, SECONDARY)
	var high := Fixture.mount(run, RECIPIENT, RECIPIENT, PRIMARY)
	Fixture.mount(run, RECIPIENT, RECIPIENT, observer)
	Fixture.damage(run, DD_Request.for_turn(ENEMY, RECIPIENT, 1))
	assert_eq(target["hp"], 9)
	assert_true(target["powers"].has(low["key"]) and target["powers"].has(high["key"]))
	assert_eq(run.input_record.trace.filter(func(row): return row["kind"] == "survival_adopted").size(), 0)

	var lethal := Fixture.damage(run, DD_Request.for_turn(ENEMY, RECIPIENT, 100))
	assert_eq(target["hp"], 1)
	assert_eq(target["energy"], 4)
	assert_true(target["powers"].has(low["key"]) and not target["powers"].has(high["key"]))
	var choices := run.input_record.trace.filter(func(row): return row["kind"] == "survival_adopted")
	assert_eq(choices.size(), 1)
	if choices.size() != 1:
		return
	var adoption: Dictionary = choices[0]["details"]
	assert_eq(adoption["candidates"].map(func(value): return value["power_instance_id"]),
		[low["after"]["instance_id"], high["after"]["instance_id"]])
	assert_eq(adoption["adopted"]["power_instance_id"], high["after"]["instance_id"])
	var facts := run.input_record.facts.filter(func(fact): return fact["damage_id"] == lethal)
	var consumed := facts.filter(func(fact): return fact["kind"] == "power_changed")
	var losses := facts.filter(func(fact): return fact["kind"] == "health_lost")
	assert_eq(consumed.size(), 1)
	assert_eq(losses.size(), 1)
	if consumed.size() != 1 or losses.size() != 1:
		return
	assert_eq(consumed[0]["power_instance_id"], high["after"]["instance_id"])
	assert_true(consumed[0]["fact_sequence"] < losses[0]["fact_sequence"])
	assert_eq(losses[0]["actual_damage"], 8)
	assert_eq(losses[0]["caster"], "")
	assert_eq(losses[0]["caster_side"], "")

	Fixture.damage(run, DD_Request.for_turn(ENEMY, RECIPIENT, 100))
	assert_eq(target["hp"], 1)
	assert_eq(target["energy"], 4, "Saving a unit at 1 HP causes zero actual HP loss")
	assert_false(target["powers"].has(low["key"]))


func test_limited_stats_consume_only_if_their_integer_formula_stage_changed() -> void:
	var attack := _limited_power("sharp", {Ctx_ReadAttributes.ATTACK_BONUS: 1}, "damage")
	var defense := _limited_power("hard", {Ctx_ReadAttributes.DEFENSE_BONUS: 1}, "damage")
	var dampen := _limited_power("dampen", {Ctx_ReadAttributes.ATTACK_BONUS: -30}, "damage")
	var run := _candidate([attack, defense, dampen])
	if run == null:
		return
	var issuer: Dictionary = run.table.units[ENEMY]
	var target: Dictionary = run.table.units[RECIPIENT]
	issuer.base_attack = 21
	target.base_defense = 10
	target.energy = 0
	var sharp := Fixture.mount(run, ENEMY, ENEMY, attack)
	var hard := Fixture.mount(run, RECIPIENT, RECIPIENT, defense)
	Fixture.damage(run, DD_Request.for_turn(ENEMY, RECIPIENT, 10))
	assert_true(issuer.powers.has(sharp.key), "21 and 22 both scale to 2 at 10%")
	assert_true(target.powers.has(hard.key), "Defense 10 and 11 both reduce the raw 2 to 1")
	target.base_defense = 0
	Fixture.damage(run, DD_Request.for_turn(ENEMY, RECIPIENT, 100))
	assert_false(issuer.powers.has(sharp.key), "At 100% the raw attack gains a point")
	assert_false(target.powers.has(hard.key), "Defense 1 reduces the raw 22 to 21")
	var spent := Fixture.mount(run, ENEMY, ENEMY, dampen)
	var previous: int = target.hp
	Fixture.damage(run, DD_Request.for_turn(ENEMY, RECIPIENT, 100))
	assert_eq(target.hp, previous)
	assert_false(issuer.powers.has(spent.key), "An attack reduction that changed 21 raw damage to zero was adopted")


func test_healing_reads_only_eligible_uses_and_spends_an_actual_action_bonus_once() -> void:
	var on_damage := _limited_power("damage_bonus", {Ctx_ReadAttributes.ATTACK_BONUS: 10}, "damage")
	var on_action := _limited_power("action_bonus", {Ctx_ReadAttributes.ATTACK_BONUS: 5}, "action")
	var run := _candidate([on_damage, on_action])
	if run == null:
		return
	var issuer: Dictionary = run.table.units[ENEMY]
	var target: Dictionary = run.table.units[RECIPIENT]
	issuer.base_attack = 20
	var damage_use := Fixture.mount(run, ENEMY, ENEMY, on_damage)
	var action_use := Fixture.mount(run, ENEMY, ENEMY, on_action)
	run.begin_action({"kind": "enemy", "actor": ENEMY, "skill": "heal", "selected_target": RECIPIENT})
	target.hp = target.max_hp - 1
	assert_eq(Fixture.heal(run, ENEMY, RECIPIENT, 100).actual, 1)
	assert_eq(issuer.powers[action_use.key].used_in_action_id, "")
	target.hp = 1
	assert_eq(Fixture.heal(run, ENEMY, RECIPIENT, 100).actual, 25, "Damage-only attack cannot raise healing")
	assert_eq(issuer.powers[action_use.key].used_in_action_id, run.current_action_id())
	Fixture.heal(run, ENEMY, RECIPIENT, 100)
	Resolve_ConsumePower.finish_action(run, run.current_action_id())
	run.end_action()
	assert_false(issuer.powers.has(action_use.key))
	assert_true(issuer.powers.has(damage_use.key))
	Fixture.damage(run, DD_Request.new(ENEMY, RECIPIENT, 100, 0))
	assert_false(issuer.powers.has(damage_use.key))


func test_sibling_recipient_changes_are_published_before_a_response_rewrites_the_other_unit() -> void:
	var recover := BattlePowerDefinition.new()
	recover.id = "recover_for_provider"
	recover.display_name = recover.id
	recover.reactions = [Fixture.reaction("recover_for_provider", "health_lost", "target", [],
		[Fixture.operation("change_energy", "power.source", {"amount": 7})])]
	var run := _candidate([recover])
	if run == null:
		return
	var provider := "a:guard"
	var covered: Dictionary = run.table.units[RECIPIENT]
	var guard_unit: Dictionary = run.table.units[provider]
	covered.energy = 20
	guard_unit.energy = 20
	run.table.units[ENEMY].base_attack = 20
	Fixture.mount(run, RECIPIENT, provider, run.catalog.power("guard_cover"))
	Fixture.mount(run, RECIPIENT, provider, recover)
	var previous := run.table.duplicate(true)
	var first := run.input_record.facts.size()
	var damage := Fixture.damage(run, DD_Request.new(ENEMY, RECIPIENT, 100, 10))
	var facts := run.input_record.facts.slice(first)
	var gains := facts.filter(func(fact): return fact.kind == "energy_changed" and fact.recipient == provider)
	assert_eq(gains.map(func(fact): return fact.energy), [15, 22])
	var hits := facts.filter(func(fact): return fact.kind == "hit")
	if gains.size() == 2 and hits.size() == 2:
		assert_eq(gains[0].share_id, hits[1].share_id, "The provider's actual debit belongs to the provider's share")
		assert_eq(gains[1].share_id, "", "The later recovery is a new effect")
		assert_eq(gains[1].operation_source.share_id, hits[0].share_id, "The recovery keeps the triggering share as its origin")
	assert_eq(guard_unit.energy, 22)
	var playback := BattlePlayback.new()
	var visible: Array[int] = []
	playback.fact_revealed.connect(func(fact: Dictionary, _caption: String):
		if fact.kind == "energy_changed" and fact.recipient == provider:
			visible.append(playback.frame.units[provider].energy))
	playback.start(previous, run.table, facts, damage)
	playback._process(100.0)
	assert_eq(visible, [15, 22], "The frame never rolls an already-recovered provider back to the batch snapshot")
	playback.free()


func test_queued_dot_response_damage_keeps_the_queue_origin_without_a_skill() -> void:
	var echo := BattlePowerDefinition.new()
	echo.id = "echo_dot"
	echo.display_name = echo.id
	echo.reactions = [Fixture.reaction("echo_noncontact", "health_lost", "target",
		[{"left": "event.confirms_hit", "compare": "eq", "right": false}],
		[Fixture.operation("deal_damage", "power.source", {"power_percent": 100})])]
	var run := _candidate([echo])
	if run == null:
		return
	Fixture.mount(run, RECIPIENT, ENEMY, echo)
	var origin := {"reaction_id": "poison_tick"}
	var request := DD_Request.for_turn(ENEMY, RECIPIENT, 100, origin)
	run.requests.enqueue_turn_damage(run, "turn_prepare", request)
	for due in run.requests.take_turn_damage_batch(run, "turn_prepare"):
		Fixture.damage(run, due)
	var hits := run.input_record.facts.filter(func(fact): return fact.kind == "health_lost")
	assert_eq(hits.size(), 2)
	if hits.size() == 2:
		assert_ne(hits[0].damage_id, hits[1].damage_id)
		assert_eq(hits.map(func(fact): return fact.request_id), [request.request_id, request.request_id])
		assert_eq(hits.map(func(fact): return fact.request_operation_source), [origin, origin])
		assert_eq(hits[1].operation_source.reaction_id, "echo_noncontact")
		assert_eq(hits[1].caster, "")


func _limited_power(id: String, values: Dictionary, scope: String) -> BattlePowerDefinition:
	var power := BattlePowerDefinition.new()
	power.id = id
	power.display_name = id
	power.values = values
	power.use_scope = scope
	power.uses = 1
	return power


func _candidate(powers: Array[BattlePowerDefinition]) -> BattleCandidate:
	var defaults: NewGameDefaults = load("res://10_Content/NewGame/defaults.tres")
	var paths := defaults.party.map(func(character: CharacterDefinition): return character.resource_path)
	var prepared := BattlePrepareRoom.prepare("damage_contract", "res://10_Content/Battle/Encounters/GuardDemo/guard_demo.tres", {"party": paths})
	var entry := prepared["entry"] as BattleEntry
	assert_true(entry != null)
	if entry == null:
		return null
	for power in powers:
		entry.catalog.add_power(power)
	var built := BattleBuildInitialState.build(entry.party, "damage_contract", entry.catalog)
	assert_eq(built.get("error", ""), "")
	if not built.has("state"):
		return null
	return Fixture.candidate(built["state"], entry.catalog)
