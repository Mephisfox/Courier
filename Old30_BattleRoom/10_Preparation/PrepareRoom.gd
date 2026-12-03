class_name BattlePrepareRoom
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][RoomPreparation][Rev: 7] Prepare the selected room's catalog and entry snapshot
## @GenChain: [World snapshot and encounter path] -> (load reachable content and the shared exhaustion Power, resolve modifiers, validate the entry and build the starting table) -> [BattleEntry]
## @GenUnit: Return: Prepared entry or validation error | SafeOverflow: Publish inputs only after preparing the initial snapshot
## @Invariant: Authority: Admission and loading for room entry | LegalPath: Load once before entry | Never: Read live World state during combat


static func prepare(map_location: String, encounter_path: String, world: Dictionary) -> Dictionary:
	if not ResourceLoader.exists(encounter_path):
		return {"entry": null, "error": "找不到战斗遭遇：%s" % encounter_path}
	var selected_encounter := load(encounter_path) as BattleEncounter
	if selected_encounter == null:
		return {"entry": null, "error": "遭遇的资源类型无效：%s" % encounter_path}
	var party_paths: Variant = world.get("party")
	var world_modifiers: Variant = world.get("modifiers", {})
	if not party_paths is Array or not world_modifiers is Dictionary:
		return {"entry": null, "error": "开战需要有效的编队和局外修正。"}
	var content := BattleCatalog.new()
	var party_ids: Array[String] = []
	var load_error := _load_catalog(content, selected_encounter, party_paths, party_ids)
	if not load_error.is_empty():
		return {"entry": null, "error": load_error}
	var resolved_modifiers: Dictionary = world_modifiers.duplicate(true)
	var by_path: Variant = resolved_modifiers.get("units")
	if by_path is Dictionary:
		var by_id := {}
		for index in party_paths.size():
			var path: String = party_paths[index]
			if by_path.has(path):
				by_id[party_ids[index]] = by_path[path]
		resolved_modifiers["units"] = by_id
	var entry := BattleEntry.new(map_location, content, party_ids, resolved_modifiers)
	var table_id := "%s:%d" % [map_location, entry.get_instance_id()]
	var error := BattleEntryValidation.check(party_ids, table_id, content, resolved_modifiers)
	if not error.is_empty():
		return {"entry": null, "error": error}
	entry.initial = BattleBuildInitialState.from_validated(party_ids, table_id, content, resolved_modifiers)
	return {"entry": entry, "error": ""}


static func _load_catalog(content: BattleCatalog, selected_encounter: BattleEncounter,
		party_paths: Array, party_ids: Array[String]) -> String:
	var exhaustion_path: String = ProjectSettings.get_setting("battle/content/exhaustion_power", "")
	if not ResourceLoader.exists(exhaustion_path):
		return "找不到共用力竭 Power 配置"
	content.exhaustion = load(exhaustion_path) as BattlePowerDefinition
	if content.exhaustion == null:
		return "共用力竭资源类型无效"
	content.add_power(content.exhaustion)
	content.encounter = selected_encounter
	for path: Variant in party_paths:
		if not path is String or not ResourceLoader.exists(path):
			return "找不到编队的角色资料：%s" % str(path)
		var character := load(path) as CharacterDefinition
		if character == null:
			return "编队的角色资料类型无效：%s" % path
		var error := _load_unit(content, character, false)
		if not error.is_empty():
			return error
		party_ids.append(character.id)
	for index in selected_encounter.enemy_seats.size():
		var enemy := selected_encounter.enemy_seats[index]
		if enemy == null:
			return "遭遇 %s 的敌方站位 %d 缺少角色资料。" % [selected_encounter.display_name, index + 1]
		var error := _load_unit(content, enemy, true)
		if not error.is_empty():
			return error
	return ""


static func _load_unit(content: BattleCatalog, definition: CharacterDefinition, enemy: bool) -> String:
	var path := definition.combat_path
	if not ResourceLoader.exists(path):
		return "找不到 %s 的战斗配置：%s" % [definition.display_name, path]
	var loadout := load(path) as BattleLoadout
	if loadout == null:
		return "%s 的战斗配置类型无效：%s" % [definition.display_name, path]
	content.add_unit(definition, loadout, enemy)
	return ""
