extends GutTest
## @GenDomain: [tests][Gear][TestContract][Rev: 1] Exercise equipment ownership, room snapshots and opening grants
## @GenChain: [Authored gear and character records] -> (wear, prepare, open and replace) -> [Panel values and exact Power instances]
## @GenUnit: Return: Isolated ownership, formula and timing assertions
## @Invariant: Authority: Public game outcomes | LegalPath: Use production preparation and resolution | Never: Modify authored content or the player's save
## @TestTier: silver
## @TestBasis: 30_BattleRoom/10_Preparation/README.md

const DEFAULTS := preload("res://10_Content/NewGame/defaults.tres")
const RING := preload("res://10_Content/Gear/training_ring.tres")
const BRACERS := preload("res://10_Content/Gear/breath_bracers.tres")
const CHARM := preload("res://10_Content/Battle/Powers/return_breath.tres")
const F := preload("res://tests/support/battle_test_content.gd")
const ENCOUNTER := "res://10_Content/Battle/Encounters/regular.tres"
const BREAKER := "a:breaker"
const RESERVE := "a:reserve"


func _world() -> Dictionary:
	return {"party": DEFAULTS.party.map(func(unit): return unit.resource_path), "equipment": {}}


func _prepare(world: Dictionary) -> BattleEntry:
	var prepared := BattlePrepareRoom.prepare("personal_gear", ENCOUNTER, world)
	assert_eq(prepared.error, "")
	return prepared.entry


func test_individual_copies_and_fixed_slots() -> void:
	var items := GearInventory.starting([RING, RING, BRACERS])
	var party: Array = _world().party
	assert_true(GearInventory.change(items, party[0], GearDefinition.Slot.ACCESSORY, "1"))
	assert_false(GearInventory.change(items, party[1], GearDefinition.Slot.ACCESSORY, "1"))
	assert_true(GearInventory.change(items, party[1], GearDefinition.Slot.ACCESSORY, "2"))
	assert_false(GearInventory.change(items, party[0], GearDefinition.Slot.HEAD, "3"))
	assert_true(GearInventory.valid(items, party))
	assert_eq(items["1"].wearer, party[0])
	assert_eq(items["2"].wearer, party[1])
	items["2"].wearer = party[0]
	assert_false(GearInventory.valid(items, party))
	assert_true(GearInventory.valid({}, party))


func test_native_gear_fields_and_all_three_panel_attributes() -> void:
	var editable := []
	for property in RING.get_property_list():
		if property.usage & PROPERTY_USAGE_EDITOR:
			editable.append(property.name)
	for key in ["id", "display_name", "slot", "stats", "starting_powers"]:
		assert_true(editable.has(StringName(key)), key)
	assert_eq(GearDefinition.SLOT_NAMES, ["头", "手", "脚", "胸", "饰品"])
	var piece := GearDefinition.new()
	piece.stats.max_hp = 8
	piece.stats.attack = 2
	piece.stats.defense = 3
	var loadout := load(DEFAULTS.party[1].combat_path) as BattleLoadout
	var preview := loadout.panel([piece, RING])
	assert_eq([preview.total.max_hp, preview.total.attack, preview.total.defense], [158, 66, 3])
	assert_eq([loadout.stats.max_hp, loadout.stats.attack, loadout.stats.defense], [150, 54, 0])


func test_locked_panel_is_shared_by_preview_and_battle_formula() -> void:
	var world := _world()
	var path: String = world.party[1]
	var loadout := load((load(path) as CharacterDefinition).combat_path) as BattleLoadout
	var panel := loadout.panel([RING])
	assert_eq([panel.own.attack, panel.gear.attack, panel.total.attack], [54, 10, 64])
	var bare := _prepare(world)
	assert_eq(bare.initial.units[BREAKER].base_attack, 54)
	world.equipment[path] = [RING.resource_path]
	for battle in 2:
		var entry := _prepare(world)
		var session := BattleSession.new(entry.initial, entry.catalog)
		assert_eq(session.begin().error, "")
		var run := F.candidate(session.checkpoint(), entry.catalog)
		assert_eq(Resolve_Attack.for_heal(run, BREAKER).value, 64)
	world.equipment.clear()
	assert_eq(_prepare(world).initial.units[BREAKER].base_attack, 54)
	assert_eq(loadout.stats.attack, 54)


func test_equipment_grant_survives_replacement_and_actually_recovers_energy() -> void:
	var world := _world()
	world.equipment[world.party[4]] = [BRACERS.resource_path]
	var entry := _prepare(world)
	assert_eq(entry.catalog.power(CHARM.id), CHARM)
	var session := BattleSession.new(entry.initial, entry.catalog)
	assert_eq(session.begin().error, "")
	var run := F.candidate(session.checkpoint(), entry.catalog)
	var mounted := F.starting_power(run.table.units[RESERVE], CHARM.id)
	assert_eq(mounted.get("layers"), 3)
	var key: String = mounted.power_key
	var before: String = mounted.instance_id
	# A partly consumed reserve distinguishes preserving the mount from a fresh grant.
	run.table.units[RESERVE].powers[key].layers = 2
	run.table.units[BREAKER].hp = 0
	var replaced := Progress_EnterReplacement.new().execute(run, {"fallen_unit": BREAKER, "request_id": "test/replace"})
	assert_eq(replaced, "")
	assert_eq(run.table.allies[1], RESERVE)
	var unit: Dictionary = run.table.units[RESERVE]
	assert_eq([unit.powers[key].instance_id, unit.powers[key].layers], [before, 2])
	unit.energy = 0
	run.begin_action({"kind": "enemy", "actor": "e:boss", "selected_target": RESERVE, "skill": "test"})
	F.damage(run, DD_Request.new("e:boss", RESERVE, 30, 0))
	assert_eq(run.failure, "")
	assert_eq([unit.energy, unit.powers[key].layers, unit.powers[key].instance_id], [4, 1, before])


func test_combined_grants_validate_in_order_and_use_normal_reapplication() -> void:
	var original := DEFAULTS.party[1]
	var loadout := (load(original.combat_path) as BattleLoadout).duplicate() as BattleLoadout
	var native := CHARM.duplicate() as BattlePowerDefinition
	native.id = "native"
	var first := GearDefinition.new()
	first.slot = GearDefinition.Slot.HEAD
	var grant := CHARM.duplicate() as BattlePowerDefinition
	grant.id = "from_head"
	first.starting_powers = [grant]
	loadout.starting_powers = [native, CHARM]
	var entry := _prepare(_world())
	var catalog := entry.catalog
	catalog.units.erase(catalog.unit(original.id))
	catalog.add_unit(original, loadout, false, [first, BRACERS])
	assert_eq(catalog.unit(original.id).starting_powers, ["native", CHARM.id, "from_head", CHARM.id])
	assert_eq(catalog.validation_error(), "")
	var session := BattleSession.new(entry.initial, catalog)
	var opened := session.begin()
	assert_eq(opened.error, "")
	var mounts := opened.facts.filter(func(f): return f.kind == "power_changed" and f.target == BREAKER)
	assert_eq(mounts.map(func(f): return f.after.definition), ["native", CHARM.id, "from_head", CHARM.id])
	assert_eq(mounts[-1].before.instance_id, mounts[1].after.instance_id)
	assert_eq(F.starting_power(opened.state.units[BREAKER], CHARM.id).layers, 3)


func test_equipment_op_references_and_combined_ambiguity_reach_catalog() -> void:
	var member := DEFAULTS.party[1]
	var loadout := (load(member.combat_path) as BattleLoadout).duplicate() as BattleLoadout
	var linked := CHARM.duplicate() as BattlePowerDefinition
	linked.id = "nested_grant"
	var install := OpApplyPower.new()
	install.timing = "hit_confirmed"
	install.target = "event.requested_target"
	install.power = linked
	var granted := CHARM.duplicate() as BattlePowerDefinition
	granted.id = "gear_grant"
	granted.operations = [install]
	var piece := BRACERS.duplicate() as GearDefinition
	piece.starting_powers = [granted]
	var catalog := _prepare(_world()).catalog
	catalog.units.erase(catalog.unit(member.id))
	catalog.add_unit(member, loadout, false, [piece])
	assert_eq(catalog.power(linked.id), linked)
	assert_eq(catalog.validation_error(), "")
	var first := OpModifyDamageTaken.new()
	first.percent = 90
	var second := OpModifyDamageTaken.new()
	second.percent = 50
	granted.operations = [first]
	var native := CHARM.duplicate() as BattlePowerDefinition
	native.id = "native_factor"
	native.operations = [second]
	loadout.starting_powers = [native]
	catalog.units.erase(catalog.unit(member.id))
	catalog.add_unit(member, loadout, false, [piece])
	var reason := catalog.validation_error()
	assert_true(granted.id in reason and native.id in reason and "取整" in reason, reason)
