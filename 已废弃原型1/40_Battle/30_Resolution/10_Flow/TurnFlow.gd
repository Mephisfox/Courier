extends RefCounted
## @GenDomain: [40_Battle][Combat][TurnFlow][Rev: 1] TurnFlow advances the team window and applies reserve placement
## @GenChain: [Completed action chain or reserve choice] -> (update phase, seats or round) -> [Next window and ordered facts]
## @GenUnit: Return: Eligible combatants and replacement targets, or updated window facts
## @Invariant: Authority: Team phases, round renewal and reserve seating | LegalPath: Settle only after the action chain | Never: Derive player action order from seat order

const Catalog := preload("res://100_Content/content_catalog.gd")
const Interpreter := preload("res://40_Battle/30_Resolution/20_Interpreter/RuleInterpreter.gd")
const Resources := preload("res://40_Battle/30_Resolution/30_Operations/ResourceOperations.gd")


static func eligible_actors(table: Dictionary) -> Array:
	if table["phase"] != "player" or not table["offer"].is_empty():
		return []
	return living(table, "ally").filter(func(id): return int(table["action_uses"].get(id, 0)) > 0)


static func replacement_choices(table: Dictionary) -> Array:
	if table["reserve"].is_empty() or table["phase"] == "finished":
		return []
	if not table["offer"].is_empty():
		return table["offer"].duplicate()
	return fallen(table) if table["phase"] == "player" else []


static func replace(table: Dictionary, facts: Array[Dictionary], queue: Array[Dictionary], target: String) -> void:
	var reserve: String = table["reserve"]
	var slot: int = table["allies"].find(target)
	table["allies"][slot] = reserve
	table["reserve"] = ""
	table["offer"] = []
	facts.append({"kind": "replacement", "target": target, "reserve": reserve, "slot": slot})
	Interpreter.dispatch("unit_entered", table, facts, queue, {"source": reserve, "target": reserve, "original": target})


static func settle_window(table: Dictionary, facts: Array[Dictionary]) -> void:
	if table["phase"] == "finished":
		return
	if living(table, "enemy").is_empty():
		finish(table, facts, "ally")
		return
	if not table["offer"].is_empty():
		return
	if living(table, "ally").is_empty():
		finish(table, facts, "enemy")
		return
	if table["phase"] == "player":
		if not eligible_actors(table).is_empty():
			return
		table["phase"] = "enemy"
		table["enemy_cursor"] = 0
	var order := Catalog.encounter(table["encounter"]).enemy_order
	while int(table["enemy_cursor"]) < order.size():
		if alive(table, "e:" + order[table["enemy_cursor"]]):
			return
		table["enemy_cursor"] += 1
	table["round"] += 1
	facts.append({"kind": "round", "value": table["round"]})
	var allies := living(table, "ally")
	for id: String in allies + living(table, "enemy"):
		var unit: Dictionary = table["units"][id]
		Resources.change_energy(unit, 10)
		Resources.record(facts, unit)
	table["action_uses"].clear()
	for id: String in allies:
		table["action_uses"][id] = 1
	table["phase"] = "player"
	table["enemy_cursor"] = 0


static func living(table: Dictionary, side: String) -> Array:
	var seats: Array = table["allies"] if side == "ally" else table["enemies"]
	return seats.filter(func(id): return alive(table, id))


static func fallen(table: Dictionary) -> Array:
	var seats: Array = table["allies"]
	return seats.filter(func(id): return not alive(table, id))


static func alive(table: Dictionary, id: String) -> bool:
	return int(table["units"].get(id, {}).get("hp", 0)) > 0


static func finish(table: Dictionary, facts: Array[Dictionary], winner: String) -> void:
	table["phase"] = "finished"
	table["winner"] = winner
	table["offer"] = []
	facts.append({"kind": "finish", "winner": winner})
