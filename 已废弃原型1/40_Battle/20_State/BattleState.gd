extends RefCounted
## @GenDomain: [40_Battle][Combat][Checkpoint][Rev: 2] BattleState initializes, migrates and validates a resumable battle
## @GenChain: [Formation and encounter or saved table] -> (expand initial state or check invariants) -> [Compatible battle checkpoint]
## @GenUnit: Return: Initial checkpoint or validation result
## @Invariant: Authority: Checkpoint shape and rules compatibility | LegalPath: Store only compatible content IDs and runtime state | Never: Infer a free turn from a legacy seat cursor

const RULES_VERSION := 3
const MAX_ENERGY := 40
const MAX_CHARGE := 100
const V2_SIGNATURE := "5a5fe04010e47bc882033b5d8f690560908b9349816fcfb1f8cbe58d14c84410"
const V3_MIGRATION_SIGNATURE := "ca850d087679b8dc27b64e1c6a754586df23836e44158c954bdc0a3dce75d7fd"

const Catalog := preload("res://100_Content/content_catalog.gd")


static func encounter_error(party: Array, encounter_id: String) -> String:
	var encounter := Catalog.encounter(encounter_id)
	if encounter == null:
		return "未知战斗遭遇"
	if encounter.opening_guard_hp > 0 and _starting_guard(party).is_empty():
		return "援护演示需要一名首发援护盾"
	return ""


static func new_game(party: Array, encounter_id: String, table_id: String) -> Dictionary:
	var encounter := Catalog.encounter(encounter_id)
	var allies := []
	var enemies := []
	var units := {}
	var uses := {}
	for index in range(party.size()):
		var id := "a:" + String(party[index])
		units[id] = _unit(id, party[index])
		if index < 4:
			allies.append(id)
			uses[id] = 1
	for definition_id in encounter.enemy_seats:
		var id := "e:" + definition_id
		enemies.append(id)
		units[id] = _unit(id, definition_id)
	var opening_target := ""
	if encounter.opening_guard_hp > 0:
		var guard := _starting_guard(party)
		units[guard]["hp"] = mini(encounter.opening_guard_hp, int(units[guard]["max_hp"]))
		var preferred := "a:" + encounter.opening_focus_unit
		if preferred in allies and preferred != guard:
			opening_target = preferred
		else:
			for id: String in allies:
				if id != guard:
					opening_target = id
					break
	var rng := RandomNumberGenerator.new()
	rng.seed = encounter.seed_value
	return {
		"rules_version": RULES_VERSION, "content_signature": Catalog.battle_signature(),
		"table_id": table_id, "step": 0, "round": 1, "phase": "player", "winner": "",
		"action_uses": uses, "enemy_cursor": 0,
		"allies": allies, "enemies": enemies, "units": units, "reserve": "a:" + String(party[4]),
		"boss_timer": encounter.timer_turns, "rng": rng.state,
		"offer": [], "encounter": encounter_id, "opening_target": opening_target,
	}


static func is_valid(table: Dictionary) -> bool:
	if table.get("rules_version") != RULES_VERSION or table.get("content_signature") != Catalog.battle_signature():
		return false
	for field in ["table_id", "phase", "winner", "reserve", "encounter", "opening_target"]:
		if not table.get(field) is String:
			return false
	for field in ["step", "round", "enemy_cursor", "boss_timer", "rng"]:
		if not table.get(field) is int:
			return false
	for field in ["allies", "enemies", "offer"]:
		if not table.get(field) is Array:
			return false
	if not table.get("units") is Dictionary or not table.get("action_uses") is Dictionary:
		return false
	var encounter := Catalog.encounter(table["encounter"])
	if encounter == null or table["table_id"].is_empty() or table["step"] < 0 or table["round"] < 1:
		return false
	if table["phase"] not in ["player", "enemy", "finished"] or table["allies"].size() != 4 or table["enemies"].size() != encounter.enemy_seats.size():
		return false
	if table["enemy_cursor"] < 0 or table["enemy_cursor"] > encounter.enemy_order.size() or table["boss_timer"] < 0 or table["boss_timer"] > encounter.timer_turns:
		return false
	if not _valid_units(table, encounter):
		return false
	var units: Dictionary = table["units"]
	var reserve: String = table["reserve"]
	var seen := {}
	for id in table["offer"]:
		if not id is String or id not in table["allies"] or seen.has(id) or units[id]["hp"] != 0:
			return false
		seen[id] = true
	if not table["offer"].is_empty() and (reserve.is_empty() or table["phase"] == "finished"):
		return false
	for id in table["action_uses"]:
		var uses: Variant = table["action_uses"][id]
		if not id is String or id not in table["allies"] or units[id]["hp"] <= 0 or not _bounded_int(uses, 0, 1):
			return false
		if table["phase"] == "enemy" and uses != 0:
			return false
	var living_allies: Array = table["allies"].filter(func(id): return units[id]["hp"] > 0)
	var living_enemies: Array = table["enemies"].filter(func(id): return units[id]["hp"] > 0)
	if table["phase"] == "finished":
		return (table["winner"] == "ally" and living_enemies.is_empty()) or (table["winner"] == "enemy" and living_allies.is_empty())
	if table["winner"] != "" or living_enemies.is_empty():
		return false
	if not table["offer"].is_empty():
		return table["offer"].size() == table["allies"].size() - living_allies.size()
	if living_allies.is_empty():
		return false
	if table["phase"] == "enemy":
		return table["enemy_cursor"] < encounter.enemy_order.size() and units["e:" + encounter.enemy_order[table["enemy_cursor"]]]["hp"] > 0
	if table["enemy_cursor"] != 0:
		return false
	for id: String in living_allies:
		if int(table["action_uses"].get(id, 0)) > 0:
			return true
	return false


static func restore(table: Dictionary) -> Dictionary:
	if is_valid(table):
		return table
	if table.get("rules_version") != 2 or table.get("content_signature") != V2_SIGNATURE or Catalog.battle_signature() != V3_MIGRATION_SIGNATURE:
		return {}
	if not table.get("units") is Dictionary:
		return {}
	var migrated := table.duplicate(true)
	for id in migrated["units"]:
		var unit: Variant = migrated["units"][id]
		if not unit is Dictionary or not unit.get("rules") is Dictionary or not unit.get("guard_target") is String or not unit.get("guard_round") is int:
			return {}
		if unit["rules"].has("guard_cover") or unit.has("bindings") or unit.has("damage_modifiers"):
			return {}
		var definition := Catalog.unit(String(unit.get("definition", "")))
		if definition == null:
			return {}
		unit["bindings"] = {}
		unit["damage_modifiers"] = {}
		if "guard_cover" in definition.grants:
			unit["rules"]["guard_cover"] = 0
			if not unit["guard_target"].is_empty():
				unit["bindings"]["guard_cover"] = {"target": unit["guard_target"], "round": unit["guard_round"], "presentation": "guard"}
		elif not unit["guard_target"].is_empty():
			return {}
		unit.erase("guard_target")
		unit.erase("guard_round")
	migrated["rules_version"] = RULES_VERSION
	migrated["content_signature"] = Catalog.battle_signature()
	return migrated if is_valid(migrated) else {}


static func _valid_units(table: Dictionary, encounter: Resource) -> bool:
	var units: Dictionary = table["units"]
	var roster: Array = table["allies"]
	var reserve: String = table["reserve"]
	if units.size() != 5 + encounter.enemy_seats.size():
		return false
	for index in range(encounter.enemy_seats.size()):
		if table["enemies"][index] != "e:" + encounter.enemy_seats[index]:
			return false
	var seated := {}
	for id in roster + table["enemies"]:
		if not id is String or not units.has(id) or seated.has(id):
			return false
		seated[id] = true
		if roster.has(id) != id.begins_with("a:"):
			return false
	for id in units:
		if not id is String or not units[id] is Dictionary:
			return false
		var unit: Dictionary = units[id]
		var definition := Catalog.unit(id.substr(2))
		if definition == null or id != ("e:" if definition.enemy else "a:") + definition.id:
			return false
		if unit.get("id") != id or unit.get("definition") != definition.id or unit.get("name") != definition.display_name:
			return false
		if unit.get("side") != ("enemy" if definition.enemy else "ally") or unit.get("max_hp") != definition.hp:
			return false
		if definition.enemy and not seated.has(id):
			return false
		if not seated.has(id) and id != reserve and unit.get("hp") != 0:
			return false
		if not _bounded_int(unit.get("hp"), 0, definition.hp) or not _bounded_int(unit.get("energy"), 0, MAX_ENERGY) or not _bounded_int(unit.get("charge"), 0, MAX_CHARGE):
			return false
		if not unit.get("rules") is Dictionary or unit["rules"].size() != definition.grants.size():
			return false
		for grant_id in definition.grants:
			if not _bounded_int(unit["rules"].get(grant_id), 0, Catalog.rule(grant_id).max_count):
				return false
		if not _valid_bindings(unit, table) or not _valid_damage_modifiers(unit, table):
			return false
	if not reserve.is_empty() and (not reserve.begins_with("a:") or seated.has(reserve) or not units.has(reserve) or units[reserve]["hp"] == 0):
		return false
	return table["opening_target"].is_empty() or (units.has(table["opening_target"]) and table["opening_target"].begins_with("a:"))


static func _valid_bindings(unit: Dictionary, table: Dictionary) -> bool:
	if not unit.get("bindings") is Dictionary:
		return false
	for rule_id in unit["bindings"]:
		if rule_id not in unit["rules"]:
			return false
		var binding: Variant = unit["bindings"][rule_id]
		if not binding is Dictionary or not _bounded_int(binding.get("round"), 1, table["round"]):
			return false
		var target: Variant = binding.get("target")
		var recipient: Variant = table["units"].get(target)
		if not target is String or target == unit["id"] or not recipient is Dictionary or recipient.get("side") != unit["side"]:
			return false
		var rule := Catalog.rule(rule_id)
		if binding.get("presentation") != rule.binding_presentation:
			return false
	return true


static func _valid_damage_modifiers(unit: Dictionary, table: Dictionary) -> bool:
	if not unit.get("damage_modifiers") is Dictionary:
		return false
	for key in unit["damage_modifiers"]:
		var modifier: Variant = unit["damage_modifiers"][key]
		if not modifier is Dictionary or not _bounded_int(modifier.get("round"), 1, table["round"]):
			return false
		var owner: Variant = modifier.get("owner")
		var rule_id: Variant = modifier.get("rule")
		if not owner is String or not rule_id is String or key != "%s/%s" % [owner, rule_id]:
			return false
		var source: Variant = table["units"].get(owner)
		if not source is Dictionary or not source.get("rules") is Dictionary or not source["rules"].has(rule_id) or not _bounded_int(modifier.get("percent"), 0, 10000):
			return false
	return true


static func _bounded_int(value: Variant, low: int, high: int) -> bool:
	return value is int and value >= low and value <= high


static func _unit(id: String, definition_id: String) -> Dictionary:
	var definition := Catalog.unit(definition_id)
	var rules := {}
	for grant_id in definition.grants:
		rules[grant_id] = Catalog.rule(grant_id).initial_count
	return {
		"id": id, "definition": definition_id, "name": definition.display_name,
		"side": "enemy" if definition.enemy else "ally", "max_hp": definition.hp,
		"hp": definition.hp, "energy": MAX_ENERGY, "charge": 0,
		"bindings": {}, "damage_modifiers": {}, "rules": rules,
	}


static func _starting_guard(party: Array) -> String:
	for index in range(4):
		var definition := Catalog.unit(party[index])
		if not Catalog.skill(definition.defend).binding_rule.is_empty():
			return "a:" + definition.id
	return ""
