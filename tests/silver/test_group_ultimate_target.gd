extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 2] Verify that player reservations retain their original target
## @GenChain: [Two reservations in one playback] -> (let the first remove the second's primary target) -> [Rejected booking and fresh player choice]
## @GenUnit: Return: FIFO, primary target, payment and empty-target assertions
## @Invariant: Authority: Tests of queued group admission | LegalPath: Submit and complete published windows through BattleSession | Never: Change the committed table after reservation
## @TestTier: silver
## @TestBasis: Battle 目标与站位治理方案.md

const Fixture := preload("res://tests/support/battle_test_content.gd")
const LEFT := "e:left"
const BOSS := "e:boss"
const RIGHT := "e:right"
const FIRST := "a:striker"
const SECOND := "a:medic"
const REGULAR := "a:breaker"


func test_dead_primary_cancels_group_booking_until_player_chooses_again() -> void:
	var scenario := _reserve_both(false)
	if scenario.is_empty():
		return
	var session: BattleSession = scenario.session
	var first: BattleUpdate = scenario.first
	var second := session.complete_playback(first.window.playback_id)
	assert_eq(second.error, "")
	var rejected := _records(second, "ultimate_rejected")
	assert_eq(rejected.map(func(row): return row.request_id), [scenario.request_id])
	assert_true(_records(second, "action_started").is_empty())
	assert_eq(second.state.units[SECOND].charge, 100)
	var offer: Dictionary = second.player_options[SECOND].ultimate
	assert_true(BOSS in offer.targets)
	var fresh := session.submit(BattleIntent.ultimate(second.window, SECOND, offer.skill_id, BOSS))
	assert_eq(fresh.error, "")
	var payments := _records(fresh, "action_started")
	assert_eq(payments.size(), 1)
	if payments.is_empty(): return
	assert_ne(payments[0].request_id, scenario.request_id)
	assert_eq(payments[0].details.cost.charge, 100)
	var hits := fresh.facts.filter(func(fact): return fact["kind"] == "hit")
	assert_eq(hits.map(func(fact): return fact["selected_target"]), [BOSS, BOSS])
	assert_eq(hits.map(func(fact): return fact["requested_target"]), [BOSS, RIGHT])
	assert_eq(fresh.state.units[SECOND].charge, 0)


func test_reserved_group_with_no_surviving_target_is_rejected_without_payment() -> void:
	var scenario := _reserve_both(true)
	if scenario.is_empty():
		return
	var session: BattleSession = scenario.session
	var first: BattleUpdate = scenario.first
	var second := session.complete_playback(first.window.playback_id)
	assert_eq(second.error, "")
	var rejected := _records(second, "ultimate_rejected")
	assert_eq(rejected.size(), 1, "Record one rejected reservation")
	if rejected.size() != 1:
		return
	assert_eq(rejected[0]["request_id"], scenario.request_id)
	assert_eq(rejected[0]["details"]["reason"], "target_ineligible")
	assert_true(_records(second, "action_started").is_empty())
	assert_eq(second.state["units"][SECOND]["charge"], 100)
	assert_eq(second.window.kind, "terminal")


func _reserve_both(kill_all: bool) -> Dictionary:
	var defaults := load("res://10_Content/NewGame/defaults.tres") as NewGameDefaults
	var paths := defaults.party.map(func(character: CharacterDefinition): return character.resource_path)
	var prepared := BattlePrepareRoom.prepare("test_group_ultimate_target",
		"res://10_Content/Battle/Encounters/regular.tres", {"party": paths})
	assert_eq(prepared["error"], "")
	var entry: BattleEntry = prepared.get("entry")
	if entry == null:
		return {}
	var killer := Fixture.damage_skill("test_first_group_ultimate_target", 1, 100)
	killer.charge_cost = 100
	if kill_all:
		killer.effects[0].distribution = BattleOperationSpec.Distribution.GROUP

	var sweep := Fixture.damage_skill("test_second_group_ultimate_target", 1, 1)
	sweep.charge_cost = 100

	sweep.effects[0].distribution = BattleOperationSpec.Distribution.GROUP

	var opener := Fixture.damage_skill("test_regular_group_ultimate_target", 1, 0)
	killer.skill_type = "ultimate"

	Fixture.equip(entry.catalog, entry.catalog.unit("striker"), killer)
	sweep.skill_type = "ultimate"

	Fixture.equip(entry.catalog, entry.catalog.unit("medic"), sweep)
	Fixture.equip(entry.catalog, entry.catalog.unit("breaker"), opener)
	for actor in [FIRST, SECOND]:
		entry.initial["units"][actor]["charge"] = 100
	entry.initial["units"][LEFT]["hp"] = 1
	if kill_all:
		entry.initial["units"][BOSS]["hp"] = 1
		entry.initial["units"][RIGHT]["hp"] = 1
	var session := BattleSession.new(entry.initial, entry.catalog)
	assert_eq(session.begin().error, "")
	var ordinary := session.submit(BattleIntent.action(session.current_opportunity(), REGULAR, opener.id, BOSS))
	assert_true(ordinary.window != null, "Regular opener provides a playback window")
	if ordinary.window == null:
		return {}
	var first_booking := session.submit(BattleIntent.ultimate(ordinary.window, FIRST, killer.id, LEFT))
	var second_booking := session.submit(BattleIntent.ultimate(ordinary.window, SECOND, sweep.id, LEFT))
	assert_eq(first_booking.error, "")
	assert_eq(second_booking.error, "")
	var reserved := _records(second_booking, "ultimate_reserved")
	assert_eq(reserved.size(), 1, "Second ultimate enters the same playback queue")
	if reserved.size() != 1:
		return {}
	var first := session.complete_playback(ordinary.window.playback_id)
	assert_eq(first.error, "")
	assert_eq(first.state["units"][LEFT]["hp"], 0)
	assert_eq(first.state["units"][SECOND]["charge"], 100)
	var starts := _records(first, "action_started")
	assert_eq(starts.map(func(row): return row["details"]["action"]["source"]), [FIRST])
	return {"session": session, "first": first, "request_id": reserved[0]["request_id"]}


func _records(update: BattleUpdate, kind: String) -> Array[Dictionary]:
	return update.trace.filter(func(record): return record["kind"] == kind)
