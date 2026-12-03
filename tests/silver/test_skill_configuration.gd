extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 3] Verify skill category serialization, costs and counter displays through the production room
## @GenChain: [Local variants of equipped skills] -> (load, publish choices, press room controls and submit wrong-route intents) -> [Slot, payment and Turn assertions]
## @GenUnit: Return: Observed action identity and reservation boundaries
## @Invariant: Authority: Configuration regression checks | LegalPath: Apply variants before catalog admission | Never: Edit cached Content or a live combat table
## @TestTier: silver
## @TestBasis: Operation 讨论记录.md

const DEFAULTS := preload("res://10_Content/NewGame/defaults.tres")
const PRACTICE := preload("res://10_Content/Battle/Encounters/Practice/practice.tres")
const MEDIC_ULT := preload("res://10_Content/Battle/Skills/medic_ultimate.tres")
const BREAKER_FIRST := preload("res://10_Content/Battle/Skills/breaker_single.tres")
const BREAKER_SECOND := preload("res://10_Content/Battle/Skills/breaker_hit.tres")
const ROOM := preload("res://30_BattleRoom/BattleRoom.tscn")
const MEDIC := "a:medic"
const BREAKER := "a:breaker"


func test_swapping_categories_moves_the_skill_and_its_slot_surcharge() -> void:
	var first := BREAKER_FIRST.duplicate() as BattleSkill
	var second := BREAKER_SECOND.duplicate() as BattleSkill
	first.skill_type = "skill_2"
	second.skill_type = "skill_1"
	var catalog := _catalog([first, second])
	var surcharge := BattlePowerDefinition.new()
	surcharge.id = "test_slot_surcharge"
	surcharge.display_name = surcharge.id
	surcharge.use_scope = "action"
	surcharge.uses = 1
	surcharge.values = {SkillActionValidator.SKILL_2_SURCHARGE: 7}
	catalog.add_power(surcharge)
	catalog.unit("breaker").starting_powers.append(surcharge.id)
	var room := await _open_room(catalog)
	if room == null:
		return
	var view := room.get_node("BattleView") as BattleView
	var choices: Dictionary = view.get("_player_options")[BREAKER]
	assert_eq(choices.skill_1.skill_id, second.id)
	assert_eq(choices.skill_1.energy_cost, second.energy_cost)
	assert_eq(choices.skill_2.skill_id, first.id)
	assert_eq(choices.skill_2.energy_cost, first.energy_cost + 7)
	var session: BattleSession = room.get("_session")
	var before := session.checkpoint()
	var seat: int = before.allies.find(BREAKER) + 1
	var card := view.get_node("ReferenceFrame/CrewCards/Card%d" % seat) as Button
	card.pressed.emit()
	var button := view.get_node("%Skill2") as Button
	button.pressed.emit()
	button.pressed.emit()
	var after := session.checkpoint()
	assert_eq(session.current_opportunity().kind, "playback")
	assert_eq(after.units[BREAKER].energy, int(before.units[BREAKER].energy) - 7)
	assert_eq(after.units["e:trainer"].energy, int(before.units["e:trainer"].energy) - first.effects[0].arguments.pose_damage)


func test_conflicting_category_names_the_owner_and_both_skills() -> void:
	var changed := BREAKER_SECOND.duplicate() as BattleSkill
	changed.skill_type = "skill_1"
	var message := _catalog([changed]).validation_error()
	for expected in ["breaker", "skill_1", BREAKER_FIRST.id, changed.id]:
		assert_true(expected in message, message)


func test_inspector_fields_and_saved_resource_follow_each_skill_type() -> void:
	var skill := MEDIC_ULT.duplicate() as BattleSkill
	var path := OS.get_temp_dir().path_join("magical-skill-%s.tres" % ResourceUID.create_id())
	register_cleanup(func(): DirAccess.remove_absolute(path))
	var specific := ["energy_cost", "charge_cost", "counter_type", "counter_count", "immediate"]
	var fields := {"skill_1": ["energy_cost", "immediate"], "skill_2": ["energy_cost", "immediate"],
		"defend": ["immediate"], "ultimate": ["counter_type", "charge_cost"]}
	for category: String in ["ultimate", "skill_1", "skill_2", "defend"]:
		skill.skill_type = category
		match category:
			"ultimate": skill.charge_cost = 60
			"skill_1": skill.energy_cost = 17
			"skill_2": skill.energy_cost = 0
		for prop in skill.get_property_list():
			if prop.name in specific:
				var visible: bool = prop.name in fields[category]
				assert_eq(bool(prop.usage & PROPERTY_USAGE_EDITOR), visible, "%s Inspector %s" % [category, prop.name])
				assert_eq(bool(prop.usage & PROPERTY_USAGE_STORAGE), visible)
		assert_eq(ResourceSaver.save(skill, path), OK)
		var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as BattleSkill
		assert_eq(loaded.skill_type, category)
		assert_eq(loaded.slot(), skill.slot())
		for key in specific:
			assert_eq(loaded.get(key), skill.get(key), "%s reload %s" % [category, key])
		assert_eq(loaded.skill_type_error(), "")

	skill.skill_type = "ultimate"
	skill.charge_cost = 60
	skill.counter_type = "own_health_lost"
	skill.counter_count = 2

	assert_eq(skill.charge_cost, 0)
	for prop in skill.get_property_list():
		if prop.name in specific:
			var shown: bool = prop.name in ["counter_type", "counter_count"]
			assert_eq(bool(prop.usage & PROPERTY_USAGE_EDITOR), shown)
			assert_eq(bool(prop.usage & PROPERTY_USAGE_STORAGE), shown)
	assert_eq(ResourceSaver.save(skill, path), OK)
	var counter := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as BattleSkill
	assert_eq([counter.slot(), counter.counter_type, counter.counter_count, counter.charge_cost], ["ultimate", "own_health_lost", 2, 0])
	counter.counter_count = 0
	assert_false(counter.skill_type_error().is_empty())
	counter.counter_type = "none"
	assert_eq(counter.counter_count, 0)


func test_legacy_skill_reads_old_names_and_saves_only_current_fields() -> void:
	var path := OS.get_temp_dir().path_join("magical-old-skill-%s.tres" % ResourceUID.create_id())
	register_cleanup(func(): DirAccess.remove_absolute(path))
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("""[gd_resource type="Resource" format=3]

[ext_resource type="Script" path="res://10_Content/Battle/Definitions/BattleSkill.gd" id="Skill"]

[resource]
script = ExtResource("Skill")
category = "ally_ultimate"
target = 1
charge_cost = 80
retarget_reserved_ultimate = true
""")
	file.close()
	var skill := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as BattleSkill
	assert_eq([skill.skill_type, skill.target_rule, skill.charge_cost], ["ultimate", BattleSkill.Target.ALLY, 80])
	var fields := skill.get_property_list().filter(func(p): return p.usage & PROPERTY_USAGE_EDITOR)
	var names := fields.map(func(p): return str(p.name))
	for name: String in ["skill_type", "target_rule"]:
		assert_true(name in names)
	for name: String in ["category", "target", "retarget_reserved_ultimate"]:
		assert_false(name in names)
	assert_eq(ResourceSaver.save(skill, path), OK)
	var saved := FileAccess.get_file_as_string(path)
	assert_true('\nskill_type = "ultimate"' in saved and "\ntarget_rule = 1" in saved)
	for old_name: String in ["category", "target", "retarget_reserved_ultimate"]:
		assert_false(("\n%s = " % old_name) in saved)


func test_invalid_category_fields_and_follow_up_route_fail_catalog_admission() -> void:
	var invalid := BREAKER_FIRST.duplicate() as BattleSkill
	invalid.charge_cost = 7
	assert_true(invalid.id in _catalog([invalid]).validation_error())
	var catalog := _catalog([])
	var ally_ultimate := catalog.skill(MEDIC_ULT.id)
	catalog.unit("trainer").skills.append(ally_ultimate)
	assert_eq(catalog.validation_error(), "", "An ultimate slot belongs to either side")
	var follower := preload("res://tests/support/battle_test_content.gd").operation(
		"request_action", "event.source", {}, ally_ultimate)
	var follow_up_catalog := _catalog([])
	var power := BattlePowerDefinition.new()
	power.id = "test_unauthorized_ultimate_followup"
	power.display_name = power.id
	power.reactions = [preload("res://tests/support/battle_test_content.gd").reaction(
		"on_finish", "action_finished", "source", [], [follower])]
	follow_up_catalog.add_power(power)
	assert_true(power.id in follow_up_catalog.validation_error(), "A Power cannot bypass a player's ultimate reservation")


func test_inserted_ultimate_uses_the_authored_charge_at_the_hud_and_payment() -> void:
	var skill := MEDIC_ULT.duplicate() as BattleSkill
	skill.charge_cost = 60
	var opener := BREAKER_FIRST.duplicate() as BattleSkill
	opener.target_rule = BattleSkill.Target.ALLY
	opener.effects = [preload("res://tests/support/battle_test_content.gd").operation(
		"change_energy", "action.selected_target", {"amount": 1})]
	var room := await _open_room(_catalog([skill, opener]), 59)
	if room == null:
		return
	var session: BattleSession = room.get("_session")
	var begin := session.current_opportunity()
	var before := session.checkpoint()
	var view := room.get_node("BattleView") as BattleView
	var seat: int = before.allies.find(MEDIC) + 1
	var card := view.get_node("ReferenceFrame/CrewCards/Card%d" % seat) as BattleCrewCard
	var button := card.get_node("Ultimate") as Button
	var playback: BattlePlayback = view.get("_playback")
	var captions: Array[String] = []
	playback.fact_revealed.connect(func(_f, caption): captions.append(caption))
	assert_false(button.visible)
	assert_false("就绪" in card.get_node("%HealthStatus").text)
	assert_false(session.submit(BattleIntent.action(begin, MEDIC, skill.id, MEDIC)).error.is_empty())
	room._intent_requested(BattleIntent.action(begin, BREAKER, opener.id, MEDIC), "")
	var original := session.current_opportunity()
	assert_eq(original.kind, "playback")
	assert_true(button.visible)
	for index in 100:
		if playback.frame.units[MEDIC].charge == 60 or not playback.playing:
			break
		playback._process(0.01)
	assert_eq(playback.frame.units[MEDIC].charge, 60)
	assert_true("就绪" in card.get_node("%HealthStatus").text)
	assert_true(captions.any(func(caption): return "大招就绪" in caption))
	button.pressed.emit()
	button.pressed.emit()
	assert_eq(session.checkpoint().units[MEDIC].charge, 60)
	assert_true(BattleInsertionState.insertion_reserved(session.checkpoint(), "ultimate", MEDIC))
	playback.skip()
	var performing := session.current_opportunity()
	assert_eq(performing.kind, "playback")
	assert_ne(performing.turn_id, begin.turn_ids[MEDIC])
	assert_eq(session.checkpoint().units[MEDIC].charge, 0)
	playback.skip()
	assert_eq(BattleTurnState.for_actor(session.checkpoint(), MEDIC).id, begin.turn_ids[MEDIC])


func test_both_blood_bars_show_equipped_counters_at_reveal_and_skip() -> void:
	var ally := MEDIC_ULT.duplicate() as BattleSkill
	ally.counter_type = "own_health_lost"
	ally.counter_count = 2
	var catalog := _catalog([ally])
	var boss := preload("res://10_Content/Battle/Skills/boss_ultimate.tres").duplicate() as BattleSkill
	boss.counter_type = "own_health_lost"
	boss.counter_count = 2
	preload("res://tests/support/battle_test_content.gd").equip(catalog, catalog.unit("trainer"), boss)
	var room := await _open_room(catalog)
	if room == null: return
	var session: BattleSession = room.get("_session")
	var view := room.get_node("BattleView") as BattleView
	var playback: BattlePlayback = view.get("_playback")
	var card := view.get_node("ReferenceFrame/CrewCards/Card1") as BattleCrewCard
	var other := view.get_node("ReferenceFrame/CrewCards/Card2") as BattleCrewCard
	var meters := view.get_node("ReferenceFrame/FieldUnits/Enemy1/EnemyMeters") as BattleEnemyMeters
	assert_true(card.get_node("%UltimateCounter").is_visible_in_tree())
	assert_true(meters.get_node("%UltimateCounter").is_visible_in_tree())
	assert_eq(card.get_node("%UltimateCounter").text, "大招 2")
	assert_false(other.get_node("%UltimateCounter").visible)
	assert_false(card.get_node("%Ultimate").visible)
	assert_false(playback.frame.units[MEDIC].has("ultimate_cost"))
	var counts: Array = []
	playback.fact_revealed.connect(func(f: Dictionary, _caption):
		if f.kind == "ultimate_counter_changed":
			counts.append(meters.get_node("%UltimateCounter").text))
	for actor: String in [BREAKER, "a:striker"]:
		var window := session.current_opportunity()
		var skill := catalog.unit(actor.get_slice(":", 1)).skill_id("skill_1")
		room._intent_requested(BattleIntent.action(window, actor, skill, "e:trainer"), "")
		assert_eq(meters.get_node("%UltimateCounter").text, "大招 %d" % (2 - counts.size()))
		for tick in 400:
			if counts.size() == (1 if actor == BREAKER else 2): break
			playback._process(0.01)
		playback.skip()
	assert_eq(counts, ["大招 1", "大招 0"])
	assert_eq(session.checkpoint().units["e:trainer"].ultimate_counter.remaining, 2)
	playback.skip()
	assert_eq(meters.get_node("%UltimateCounter").text, "大招 2")
	assert_eq(card.get_node("%UltimateCounter").text, "大招 1", "The counter holder took one share of the group hit")
	meters.present(playback.frame.units[BREAKER], -1)
	assert_false(meters.get_node("%UltimateCounter").visible, "Reusing an enemy bar clears a previous counter")
	card.present(playback.frame.units[BREAKER], false, false, false)
	assert_false(card.get_node("%UltimateCounter").visible)


func _catalog(variants: Array[BattleSkill]) -> BattleCatalog:
	var catalog := BattleCatalog.new()
	catalog.encounter = PRACTICE
	catalog.exhaustion = load(ProjectSettings.get_setting("battle/content/exhaustion_power")) as BattlePowerDefinition
	catalog.add_power(catalog.exhaustion)
	for character in DEFAULTS.party:
		var original := load(character.combat_path) as BattleLoadout
		var loadout := original.duplicate() as BattleLoadout
		loadout.skills.assign(original.skills)
		for variant in variants:
			for index in loadout.skills.size():
				if loadout.skills[index].id == variant.id:
					loadout.skills[index] = variant
		catalog.add_unit(character, loadout, false)
	for enemy in PRACTICE.enemy_seats:
		catalog.add_unit(enemy, load(enemy.combat_path) as BattleLoadout, true)
	return catalog


func _open_room(catalog: BattleCatalog, charge := 100) -> BattleRoom:
	var party := DEFAULTS.party.map(func(character): return character.id)
	var entry := BattleEntry.new("test_skill_configuration", catalog, party,
		{"units": {"medic": {"opening_charge_delta": charge, "opening_energy_delta": -1}}})
	var built := BattleBuildInitialState.build(party, entry.location_id, catalog, entry.modifiers)
	assert_eq(built.error, "")
	if not built.error.is_empty():
		return null
	entry.initial = built.state
	var room := ROOM.instantiate() as BattleRoom
	register_cleanup(func(): room.free())
	assert_eq(room.prepare_entry(entry, func(_result): return "", "res://20_World/40_Map/Map.tscn"), "")
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(room)
	await tree.process_frame
	await tree.process_frame
	return room
