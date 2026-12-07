class_name BattleEntryValidation
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][EntryValidation][Rev: 1] Validate the loaded catalog, party and World modifiers before building a table
## @GenChain: [Resolved definitions and entry parameters] -> (check content, seats and modifier bounds) -> [Admission or diagnostic]
## @GenUnit: Return: Empty string or the first entry error
## @Invariant: Authority: Entry admission | LegalPath: Validate before allocating combat state | Never: Modify the catalog or the supplied party


static func check(party: Array, table_id: String, catalog: BattleCatalog,
		modifiers: Dictionary) -> String:
	if table_id.is_empty() or catalog == null:
		return "缺少本场战斗的配置"
	var content_error := catalog.validation_error()
	if not content_error.is_empty():
		return content_error
	if party.size() != 5:
		return "战斗需要四名首发和一名待机角色"
	var seen := {}
	for id in party:
		if not id is String or seen.has(id):
			return "编队包含无效或重复的角色"
		var definition := catalog.unit(id)
		if definition == null or definition.enemy:
			return "没有找到角色 %s 的战斗定义" % id
		seen[id] = true
	for key in modifiers:
		if key != "units" or not modifiers[key] is Dictionary:
			return "战斗修正格式无效"
	var unit_modifiers: Dictionary = modifiers.get("units", {})
	for id in unit_modifiers:
		if id not in seen or not unit_modifiers[id] is Dictionary:
			return "战斗修正引用了无效的编队角色"
		for key in unit_modifiers[id]:
			var amount: Variant = unit_modifiers[id][key]
			if key not in ["opening_energy_delta", "opening_charge_delta"] or not amount is int:
				return "角色 %s 的开场修正无效" % id
			if key == "opening_charge_delta":
				var limit := catalog.unit(id).max_charge
				if amount < -limit or amount > limit:
					return "角色 %s 的开场充能修正超出个人上限" % id
	return ""
