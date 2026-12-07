extends Node
## @GenDomain: [20_World][Profile][Session][Rev: 6] Own character and gear records, validate loadouts and apply room results
## @GenChain: [New-game resource references and SaveStore] -> (initialize and validate saved character paths) -> [Profile snapshots and level progress]
## @GenUnit: Return: Current saved profile | SafeOverflow: Retain the previous profile on save failure
## @Invariant: Authority: Committed outer-game state | LegalPath: Publish after SaveStore accepts the candidate | Never: Save or restore an in-progress battle

@export var defaults: NewGameDefaults

var load_notice := ""
var content_error := ""

var _store := ProfileSaveStore.new()
var _save_directory := "res://saves"
var _document: Dictionary
var _revision := 0
var _unreadable := false


func _ready() -> void:
	var initial := _new_profile()
	if not _valid_profile(initial):
		content_error = "新档的初始角色、编队或货币配置无效。"
	if not content_error.is_empty():
		if initial["party"].size() != 5:
			initial["party"] = ["", "", "", "", ""]
		_document = {"profile": initial}
		load_notice = content_error
		push_error(content_error)
		return
	if OS.has_feature("template"):
		_save_directory = OS.get_executable_path().get_base_dir().path_join("saves")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--save-dir="):
			_save_directory = argument.trim_prefix("--save-dir=")
	var loaded := _store.read_latest(_save_directory, _valid_profile)
	_document = loaded["document"] if loaded.has("document") else {"profile": initial}
	_revision = int(loaded.get("revision", 0))
	match loaded["status"]:
		"recovered":
			load_notice = "已从可用存档槽恢复。"
		"unreadable":
			_unreadable = true
			load_notice = "已有存档无法读取，当前可以浏览，保存已停用。"


func snapshot() -> Dictionary:
	var profile: Dictionary = _document["profile"]
	return profile.duplicate(true)


func battle_snapshot() -> Dictionary:
	var profile := snapshot()
	var equipped := {}
	for path: String in profile.party:
		var worn := GearInventory.worn(profile.get("gear", {}), path)
		if not worn.is_empty():
			equipped[path] = worn.map(func(piece: GearDefinition): return piece.resource_path)
	return {"party": profile.party, "modifiers": profile.get("battle_modifiers", {}), "equipment": equipped}


func location_cleared(location_id: String) -> bool:
	return location_id in _document["profile"].get("cleared_locations", [])


func commit_battle_result(result: BattleResult) -> String:
	if result == null or result.location_id.is_empty() or result.winner not in ["ally", "enemy"]:
		return "战斗结果无效。"
	var location_id := result.cleared_location()
	if location_id.is_empty() or location_cleared(location_id):
		return ""
	var candidate := snapshot()
	var cleared: Array = candidate.get("cleared_locations", [])
	cleared.append(location_id)
	candidate["cleared_locations"] = cleared
	return commit(candidate)


func commit(candidate: Dictionary) -> String:
	if not content_error.is_empty():
		return content_error
	if _unreadable:
		return "已有存档无法读取，保存已停用。"
	if not _valid_profile(candidate):
		return "玩家档案无效，无法保存。"
	var next := _document.duplicate()
	next["profile"] = candidate.duplicate(true)
	var revision := _revision + 1
	var error := _store.write(_save_directory, revision, next)
	if error != OK:
		return "保存失败（%s），可重试。" % error_string(error)
	_document = next
	_revision = revision
	return ""


func _new_profile() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var to_path := func(character: CharacterDefinition) -> String: return character.resource_path if character != null else ""
	return {
		"owned": defaults.owned.map(to_path) if defaults != null else [],
		"party": defaults.party.map(to_path) if defaults != null else [],
		"currency": defaults.currency if defaults != null else 0,
		"gear": GearInventory.starting(defaults.gear) if defaults != null else {},
		"draw_rng": rng.state,
	}


func _valid_profile(candidate: Dictionary) -> bool:
	var owned: Variant = candidate.get("owned")
	var party: Variant = candidate.get("party")
	var currency: Variant = candidate.get("currency")
	if not owned is Array or not party is Array or party.size() != 5 or not currency is int or currency < 0:
		return false
	if not candidate.get("draw_rng") is int or not candidate.get("battle_modifiers", {}) is Dictionary:
		return false
	if not GearInventory.valid(candidate.get("gear", {}), owned):
		return false
	var known := {}
	for path: Variant in owned:
		if not path is String or known.has(path) or not _valid_character_path(path):
			return false
		known[path] = true
	for path: Variant in party:
		if not path is String or not known.erase(path):
			return false
	var cleared: Variant = candidate.get("cleared_locations", [])
	if not cleared is Array:
		return false
	for location_id: Variant in cleared:
		if not location_id is String or location_id.is_empty():
			return false
	return true


func _valid_character_path(path: String) -> bool:
	if not path.begins_with("res://10_Content/Characters/") or path != path.simplify_path() or path.get_file() != "character.tres":
		return false
	if not ResourceLoader.exists(path):
		return false
	var character := load(path) as CharacterDefinition
	return character != null and not character.display_name.is_empty()
