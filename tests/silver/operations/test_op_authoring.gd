extends GutTest
## @GenDomain: [tests][Combat][TestContract][Rev: 1] Verify native Op authoring and Catalog rejection of handwritten resources
## @GenChain: [Skill or Power Op List] -> (inspect properties, edit, save and reload into a BattleCatalog) -> [Visible choices and diagnosed inputs]
## @GenUnit: Return: Assertions on authored values, conditional fields and resource-specific diagnostics
## @Invariant: Authority: Public Godot Resource and Catalog interfaces | LegalPath: Enter through the host Op List | Never: Mutate shared gameplay content
## @TestTier: silver
## @TestBasis: 10_Content/Battle/Definitions/Op配置词典.md

const WAVE := preload("res://tests/fixtures/shared_ops/wave.tres")
const CHARM := preload("res://10_Content/Battle/Powers/return_breath.tres")
const GUARD := preload("res://10_Content/Battle/Powers/guard_cover.tres")
const PANEL := preload("res://tests/fixtures/shared_ops/panel.tres")
const PAIRED_WAVE := preload("res://10_Content/Battle/Skills/paired_wave.tres")
const SPLASH := preload("res://tests/fixtures/formation/splash.tres")
const VULNERABILITY := preload("res://tests/fixtures/combat_rewrite/action_power_two_hits.tres")
const GUARD_GRANT := preload("res://tests/fixtures/shared_ops/cover_major.tres")
const CHARGE := preload("res://tests/fixtures/shared_ops/charge_power.tres")


func _fields(resource: Resource) -> Dictionary:
	var fields := {}
	for property in resource.get_property_list():
		if int(property.usage) & PROPERTY_USAGE_EDITOR:
			fields[String(property.name)] = property
	return fields


func _check_field(op: BattleOperationSpec, name: String, expected: Variant, read_only := false) -> void:
	var fields := _fields(op)
	assert_true(fields.has(name), "%s should expose %s" % [op.op, name])
	if fields.has(name):
		assert_eq(op.get(name), expected)
		assert_eq(bool(int(fields[name].usage) & PROPERTY_USAGE_READ_ONLY), read_only,
			"%s %s read-only = %s" % [op.op, name, read_only])


func _hidden(op: BattleOperationSpec, names: Array) -> void:
	var fields := _fields(op)
	for name: String in names:
		assert_false(fields.has(name), "%s should hide %s" % [op.op, name])


func _choices(op: BattleOperationSpec, name: String) -> PackedStringArray:
	var property: Dictionary = _fields(op).get(name, {})
	return String(property.get("hint_string", "")).split(",", false)


func _temp_resource() -> String:
	var file := FileAccess.create_temp(FileAccess.READ_WRITE, "battle_op_authoring", "tres", true)
	var path := file.get_path_absolute()
	file.close()
	register_cleanup(func(): DirAccess.remove_absolute(path))
	return path


func _catalog() -> BattleCatalog:
	var defaults := load("res://10_Content/NewGame/defaults.tres") as NewGameDefaults
	var party := defaults.party.map(func(member): return member.resource_path)
	var prepared := BattlePrepareRoom.prepare("authoring", "res://10_Content/Battle/Encounters/regular.tres", {"party": party})
	assert_eq(prepared.error, "")
	return prepared.entry.catalog


func test_cast_and_loss_recovery_expose_the_same_amount_and_distinct_response() -> void:
	var cast: OpChangeEnergy = WAVE.op_list[1]
	var response: OpChangeEnergy = CHARM.op_list[0]
	assert_eq(cast.get_script(), response.get_script())
	assert_eq(response.get_script().get_global_name(), &"OpChangeEnergy")
	assert_true(response.resource_name in ["", "OpChangeEnergy", "change_energy"])
	_check_field(cast, "form_timing", "on_cast", true)
	_check_field(cast, "form_target", "action.actor")
	_check_field(cast, "form_amount", 4)
	_hidden(cast, ["form_scope", "form_once_per", "form_layer_cost", "form_spend_when",
		"form_segments", "form_distribution", "form_bounce_count"])
	assert_eq(response.get("form_timing"), "health_lost")
	_check_field(response, "form_target", "power.holder")
	_check_field(response, "form_scope", "target")
	_check_field(response, "form_once_per", "action")
	_check_field(response, "form_amount", 4)
	_check_field(response, "form_layer_cost", 1)
	_check_field(response, "form_spend_when", "triggered", true)
	assert_true(_fields(response).has("form_condition_0"))
	assert_eq(response.get("form_condition_0"), "本次施放者与持有者敌对")
	_hidden(response, ["conditions", "spend_when", "spend_layers", "form_segments", "form_bounce_count"])


func test_share_and_attack_forms_keep_fixed_meaning_and_only_applicable_cost() -> void:
	var share: OpShareDamage = GUARD.op_list[0]
	_check_field(share, "form_timing", "damage_allocation", true)
	_check_field(share, "form_target", "power.source", true)
	_check_field(share, "form_percent", 50)
	_check_field(share, "form_layer_cost", 1)
	_check_field(share, "form_spend_when", "adopted", true)
	var attack: OpModifyAttack = PANEL.op_list[0]
	_check_field(attack, "form_timing", "read_attack", true)
	_check_field(attack, "form_target", "power.holder", true)
	_check_field(attack, "form_bonus", 10)
	_hidden(attack, ["form_add_condition", "form_scope", "form_once_per", "form_spend_when", "form_layer_cost",
		"form_segments", "form_distribution", "form_bounce_count"])
	var editable: Array[String] = []
	for property: Dictionary in _fields(attack).values():
		if String(property.name).begins_with("form_") and not int(property.usage) & PROPERTY_USAGE_READ_ONLY:
			editable.append(String(property.name))
	assert_eq(editable, ["form_bonus"])


func test_group_and_splash_damage_only_show_operands_for_the_selected_shape() -> void:
	var group: OpDealDamage = PAIRED_WAVE.op_list[0]
	_check_field(group, "form_segments", 2)
	_check_field(group, "form_distribution", BattleOperationSpec.Distribution.GROUP)
	_hidden(group, ["form_bounce_count", "form_splash_power_percent", "form_splash_pose_damage"])
	var splash: OpDealDamage = SPLASH.op_list[0]
	_check_field(splash, "form_splash_power_percent", 50)
	_hidden(splash, ["form_bounce_count"])
	var editable := PAIRED_WAVE.duplicate(true) as BattleSkill
	var damage: OpDealDamage = editable.op_list[0]
	damage.set("form_distribution", BattleOperationSpec.Distribution.BOUNCE)
	assert_eq(damage.distribution, BattleOperationSpec.Distribution.BOUNCE)
	assert_true(damage.bounce_count > 0)
	_check_field(damage, "form_bounce_count", damage.bounce_count)
	assert_eq(Validate_Operation.error(damage), "")


func test_named_conditions_keep_applier_identity_unit_ids_and_numeric_thresholds() -> void:
	var install: OpApplyPower = VULNERABILITY.op_list[0]
	var damage_modifier: OpModifyDamageTaken = install.power.op_list[0]
	assert_eq(damage_modifier.get("form_condition_0"), "本笔伤害来源是施加者")
	assert_eq(damage_modifier.conditions[0], {"left": "power.source", "compare": "eq", "right": "event.source"})
	var grant := GUARD_GRANT.starting_powers[1].duplicate(true) as BattlePowerDefinition
	var cover: OpApplyPower = grant.op_list[0]
	assert_eq(cover.get("form_condition_0"), "本次请求目标为指定单位")
	_check_field(cover, "form_condition_0_unit_id", "e:left")
	cover.set("form_condition_0_unit_id", "a:guard")
	assert_eq(cover.conditions[0], {"left": "event.requested_target", "compare": "eq", "right": "a:guard"})

	var power := CHARGE.duplicate(true) as BattlePowerDefinition
	var charge: OpChangeCharge = power.op_list[0]
	charge.set("form_condition_0", "持有者生命百分比低于阈值")
	charge.set("form_condition_0_hp_percent", 30)
	assert_eq(charge.conditions, [{"left": "power.holder_hp_percent", "compare": "lt", "right": 30}])
	charge.set("form_condition_0", "None")
	assert_eq(charge.conditions.size(), 0)
	charge.set("form_condition_0", "持有者生命百分比低于阈值")
	assert_eq(charge.conditions, [{"left": "power.holder_hp_percent", "compare": "lt", "right": 30}])
	assert_eq(Validate_Operation.error(charge, power), "")


func test_single_requests_and_apply_power_expose_their_resource_references() -> void:
	var skill := BattleSkill.new()
	var install := OpApplyPower.new()
	var action := OpRequestAction.new()
	var turn := OpRequestTurn.new()
	skill.op_list = [install, action, turn]
	install.set("form_power", GUARD)
	_check_field(install, "form_power", GUARD)
	assert_eq(install.linked_resource(), GUARD)
	assert_eq(install.get("form_cast_placement"), "after")
	_check_field(install, "form_distribution", BattleOperationSpec.Distribution.NONE)
	_hidden(install, ["form_segments", "form_bounce_count"])
	action.set("form_skill", WAVE)
	_check_field(action, "form_skill", WAVE)
	assert_eq(action.linked_resource(), WAVE)
	var catalog := _catalog()
	var ultimate := catalog.unit("medic").equipped_skill("ultimate")
	action.set("form_skill", ultimate)
	skill.op_list = [action]
	skill.id = "illegal_ultimate_followup"
	skill.display_name = skill.id
	catalog.add_skill(skill)
	var error := catalog.validation_error()
	assert_true(skill.id in error and ultimate.id in error and "大招" in error, error)
	for request: BattleOperationSpec in [action, turn]:
		_hidden(request, ["form_segments", "form_distribution", "form_bounce_count", "form_layer_cost"])
	_hidden(turn, ["form_amount", "form_skill", "form_power"])
	_check_field(PANEL.op_list[1], "form_bonus", 50)
	_check_field(PANEL.op_list[2], "form_percent", 150)
	_check_field(WAVE.op_list[0], "form_power_percent", 20)


func test_new_skill_op_and_edited_recovery_power_survive_uncached_reload() -> void:
	var skill := BattleSkill.new()
	skill.id = "new_authoring_skill"
	skill.display_name = skill.id
	var energy := OpChangeEnergy.new()
	skill.op_list = [energy]
	energy.set("form_target", "action.actor")
	energy.set("form_amount", 6)
	var skill_path := _temp_resource()
	assert_eq(ResourceSaver.save(skill, skill_path), OK)
	var loaded_skill := ResourceLoader.load(skill_path, "", ResourceLoader.CACHE_MODE_IGNORE) as BattleSkill
	assert_ne(loaded_skill, skill)
	assert_eq(loaded_skill.op_list.size(), 1)
	assert_eq(loaded_skill.op_list[0].describe(), energy.describe())
	assert_eq(loaded_skill.op_list[0].operands(), {"amount": 6})

	var charm := CHARM.duplicate(true) as BattlePowerDefinition
	charm.id = "edited_authoring_charm"
	var gain: OpChangeEnergy = charm.op_list[0]
	gain.set("form_layer_cost", 0)
	assert_eq([gain.spend_layers, gain.spend_when], [0, "none"])
	_hidden(gain, ["form_spend_when"])
	gain.set("form_layer_cost", 2)
	assert_eq([gain.spend_layers, gain.spend_when], [2, "triggered"])
	gain.set("form_amount", 7)
	var power_path := _temp_resource()
	assert_eq(ResourceSaver.save(charm, power_path), OK)
	var loaded_power := ResourceLoader.load(power_path, "", ResourceLoader.CACHE_MODE_IGNORE) as BattlePowerDefinition
	var reloaded: OpChangeEnergy = loaded_power.op_list[0]
	assert_ne(reloaded, gain)
	assert_eq(reloaded.describe(), gain.describe())
	assert_eq(reloaded.amount, 7)
	assert_eq(reloaded.conditions, CHARM.op_list[0].conditions)
	for path: String in [skill_path, power_path]:
		assert_false("form_" in FileAccess.get_file_as_string(path), "Editor-only fields in %s" % path)
	var catalog := _catalog()
	catalog.add_skill(loaded_skill)
	catalog.add_power(loaded_power)
	assert_eq(catalog.validation_error(), "")


func test_skill_power_cost_can_be_authored_saved_and_reloaded_with_its_energy_cost() -> void:
	var skill := SPLASH.duplicate() as BattleSkill
	skill.id = "authoring_mixed_cost"
	assert_eq(skill.power_cost, null)
	for slot: String in BattleSkill.SLOTS:
		skill.skill_type = slot
		var fields := _fields(skill)
		assert_true(fields.has("power_cost"), "%s must expose its Power cost" % slot)
		if not fields.has("power_cost"):
			return
		var price: Dictionary = fields.power_cost
		assert_eq(price.type, TYPE_OBJECT)
		assert_eq(price.hint, PROPERTY_HINT_RESOURCE_TYPE)
		assert_eq(String(price.hint_string), "BattlePowerDefinition")
		assert_true(bool(int(price.usage) & PROPERTY_USAGE_STORAGE))
		assert_eq(fields.has("energy_cost"), slot in ["skill_1", "skill_2"])
	skill.skill_type = "skill_2"
	skill.energy_cost = 9
	skill.power_cost = CHARM
	var path := _temp_resource()
	assert_eq(ResourceSaver.save(skill, path), OK)
	var saved := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as BattleSkill
	assert_ne(saved, null)
	if saved == null:
		return
	assert_eq(saved.power_cost, CHARM)
	assert_eq(saved.energy_cost, 9)
	assert_true("9 精力" in saved.tooltip())
	assert_true(CHARM.display_name in saved.tooltip())
	assert_true("3 精力" in saved.tooltip(3))
	var catalog := _catalog()
	catalog.add_skill(saved)
	var report := BattleCatalogReport.describe(catalog)
	assert_eq(report.skill_refs[saved.id].energy_cost, 9)
	assert_eq(report.skill_refs[saved.id].power_cost, CHARM.id)
	assert_eq(report.power_refs[CHARM.id].path, CHARM.resource_path)


func test_boss_cast_tooltip_and_export_reference_the_same_entry_power() -> void:
	var catalog := _catalog()
	var boss := catalog.unit("boss")
	var sweep := boss.counter_skill
	var marker := boss.inserted_turn_power
	assert_eq(sweep.power_cost, marker)
	assert_ne(marker, null)
	if marker == null:
		return
	assert_true(marker.display_name in sweep.tooltip())
	assert_false("零费" in sweep.tooltip())
	var report := BattleCatalogReport.describe(catalog)
	assert_eq(report.skill_refs[sweep.id].power_cost, report.unit_refs[boss.id].inserted_turn_power)
	assert_eq(report.power_refs[marker.id].ownership, "unit")


func test_ally_loadouts_equip_their_authored_ultimate_with_the_entry_marker_cost() -> void:
	var expected := {"阿尔班": "power_ultimate", "凯德": "power_ultimate", "莉薇娅": "power_ultimate",
		"伊莱": "power_ultimate", "塞琳": "power_ultimate", "米菈": "medic_ultimate", "罗恩": "group_restore"}
	var catalog := BattleCatalog.new()
	for member: String in expected:
		var character := load("res://10_Content/Characters/Ally/%s/character.tres" % member) as CharacterDefinition
		catalog.add_unit(character, load(character.combat_path), false)
		var unit := catalog.unit(character.id)
		var skill := unit.equipped_skill("ultimate")
		assert_ne(skill, null, member)
		if skill == null:
			continue
		assert_eq(skill.id, expected[member], member)
		assert_eq(skill.power_cost, preload("res://10_Content/Battle/Powers/inserted_turn.tres"), member)
		assert_eq(skill.power_cost, unit.inserted_turn_power, member)
		assert_eq([skill.energy_cost, skill.immediate], [0, false], member)


func test_catalog_checks_the_price_of_equipped_and_counter_only_ultimates() -> void:
	for counter_only: bool in [false, true]:
		var catalog := _catalog()
		var character := CharacterDefinition.new()
		character.id = "price_fixture"
		character.display_name = character.id
		var loadout: BattleLoadout
		var skill: BattleSkill
		if counter_only:
			loadout = preload("res://tests/fixtures/ultimate_counter/combat.tres").duplicate()
			assert_eq(loadout.counter_skill.power_cost, loadout.inserted_turn_power)
			assert_ne(loadout.counter_skill.power_cost, null)
			skill = loadout.counter_skill.duplicate()
			loadout.counter_skill = skill
		else:
			loadout = preload("res://tests/fixtures/formation/striker.tres").duplicate()
			assert_eq(loadout.insertion_mode, "none")
			for index in loadout.skills.size():
				if loadout.skills[index].is_ultimate():
					skill = loadout.skills[index].duplicate()
					loadout.skills[index] = skill
					break
		assert_ne(skill, null)
		if skill == null:
			return
		var price := BattlePowerDefinition.new()
		price.id = "skill_only_price"
		price.display_name = price.id
		skill.id = "priced_ultimate_fixture"
		skill.power_cost = price
		catalog.add_unit(character, loadout, counter_only)
		assert_eq(catalog.power(price.id), price)
		assert_eq(catalog.validation_error(), "")
		skill.power_cost = null
		var error := catalog.validation_error()
		assert_true(skill.id in error and "power_cost" in error, error)
		skill.power_cost = price
		price.mount_location = "action"
		error = catalog.validation_error()
		assert_true(skill.id in error and "单位" in error, error)


func test_incompatible_timing_is_absent_and_an_attempted_edit_preserves_the_condition() -> void:
	var charm := CHARM.duplicate(true) as BattlePowerDefinition
	var gain: OpChangeEnergy = charm.op_list[0]
	var before := gain.describe()
	assert_false("energy_changed" in _choices(gain, "form_timing"))
	gain.set("form_timing", "energy_changed")
	assert_eq(gain.describe(), before)
	gain.set("form_condition_0", "None")
	assert_true(gain.conditions.is_empty())
	assert_true("energy_changed" in _choices(gain, "form_timing"))
	gain.set("form_timing", "energy_changed")
	assert_eq(gain.timing, "energy_changed")
	assert_eq(gain.target, "power.holder")
	assert_eq(gain.once_per, "action")
	assert_eq([gain.spend_layers, gain.spend_when], [1, "triggered"])


func test_shared_op_uses_the_layers_allowed_by_both_hosts_until_detached() -> void:
	var large := BattlePowerDefinition.new()
	large.max_layers = 3
	var small := BattlePowerDefinition.new()
	small.max_layers = 1
	var share := OpShareDamage.new()
	large.op_list = [share]
	small.op_list = [share]
	var range_before := String(_fields(share)["form_layer_cost"].hint_string).split(",")
	assert_eq(range_before[1].to_int(), 1)
	assert_eq(large.op_list[0], small.op_list[0])
	var range_after := String(_fields(share)["form_layer_cost"].hint_string).split(",")
	assert_eq(range_after[1].to_int(), 1)
	small.op_list = []
	var detached_range := String(_fields(share)["form_layer_cost"].hint_string).split(",")
	assert_eq(detached_range[1].to_int(), 3)


func _invalid_power(op_script: Script, settings: String, field: String) -> void:
	var path := _temp_resource()
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("""[gd_resource type="Resource" format=3]

[ext_resource type="Script" path="res://10_Content/Battle/Definitions/Power/BattlePowerDefinition.gd" id="Power"]
[ext_resource type="Script" path="res://10_Content/Battle/Definitions/BattleOperationSpec.gd" id="Base"]
[ext_resource type="Script" path="%s" id="Op"]

[sub_resource type="Resource" id="Unauthorised"]
script = ExtResource("Op")
%s

[resource]
script = ExtResource("Power")
id = "handwritten_op"
display_name = "Handwritten"
operations = Array[ExtResource("Base")]([SubResource("Unauthorised")])
""" % [op_script.resource_path, settings])
	file.close()
	var power := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as BattlePowerDefinition
	assert_ne(power, null)
	if power == null:
		return
	var catalog := _catalog()
	catalog.add_power(power)
	var diagnostic := catalog.validation_error()
	for detail: String in [path, power.id, "条目 1", power.operations[0].op, field]:
		assert_true(detail in diagnostic, "Missing %s in %s" % [detail, diagnostic])


func test_catalog_diagnoses_illegal_handwritten_fields_after_resource_load() -> void:
	_invalid_power(OpModifyAttack, "segments = 2", "segments")
	_invalid_power(OpShareDamage, "percent = 101", "percent")
	_invalid_power(OpModifyDamageTaken, 'factor_group = "any_order"', "factor_group")
	_invalid_power(OpRequestAction, 'timing = "health_lost"\ntarget = "power.holder"', "skill")
	_invalid_power(OpShareDamage, 'spend_when = "triggered"\nspend_layers = 1', "spend_when")
	_invalid_power(OpChangeEnergy, """timing = "energy_changed"
target = "power.holder"
conditions = Array[Dictionary]([{"left":"event.caster_side","compare":"ne","right":"power.holder_side"}])""", "conditions")
	_invalid_power(OpChangeEnergy, """timing = "health_lost"
target = "power.holder"
conditions = Array[Dictionary]([{"left":"battle.round","compare":"gt","right":99}])""", "conditions")
	_invalid_power(OpChangeEnergy, """timing = "health_lost"
target = "power.holder"
segments = 2""", "segments")
