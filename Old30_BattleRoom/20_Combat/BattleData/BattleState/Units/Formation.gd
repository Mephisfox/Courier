class_name BattleFormation
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Formation][Rev: 1] Resolve occupied seats from the ordered rosters
## @GenChain: [Original enemy order, fixed ally seats and unit HP] -> (find living seats or fill one fallen ally seat) -> [Target candidates, neighbors and replacement slot]
## @GenUnit: Return: Ordered unit IDs or replaced slot | SafeOverflow: Empty neighbors or -1 for an unavailable slot
## @Invariant: Authority: Seat membership, adjacency and reserve placement | LegalPath: Project enemies from their original order | Never: Shift an allied seat or discard a fallen unit's identity


static func seated(table: Dictionary, id: String) -> bool:
	return id in table["allies"] or id in table["enemies"]


static func living(table: Dictionary, side: String) -> Array:
	var seats: Array = table["allies"] if side == "ally" else table["enemies"]
	return seats.filter(func(id): return BattleUnitState.alive(table, id))


static func opponents(table: Dictionary, actor: String) -> Array:
	var side: String = table["units"][actor]["side"]
	return living(table, "enemy" if side == "ally" else "ally")


static func splash_neighbors(table: Dictionary, anchor: String) -> Array[String]:
	var enemy: bool = anchor in table["enemies"]
	var seats: Array = table["enemies"] if enemy else table["allies"]
	var center := seats.find(anchor)
	var neighbors: Array[String] = []
	if center < 0:
		return neighbors
	for direction in [-1, 1]:
		var slot: int = center + direction
		while slot >= 0 and slot < seats.size():
			var id: String = seats[slot]
			if BattleUnitState.alive(table, id):
				neighbors.append(id)
				break
			if not enemy:
				break
			slot += direction
	return neighbors


static func fallen_allies(table: Dictionary) -> Array:
	return table["allies"].filter(func(id): return not BattleUnitState.alive(table, id))


static func fill_fallen_ally_seat(table: Dictionary, fallen: String) -> int:
	var slot: int = table["allies"].find(fallen)
	var reserve: String = table["reserve"]
	if slot < 0 or BattleUnitState.alive(table, fallen) or not BattleUnitState.alive(table, reserve):
		return -1
	table["allies"][slot] = reserve
	table["reserve"] = ""
	return slot


static func target_error(table: Dictionary, required_side: String, target: String,
		unit: Dictionary, reads: Dictionary) -> String:
	reads["target_hp"] = unit.get("hp")
	if unit.is_empty() or unit["hp"] <= 0:
		return "target_defeated_or_missing"
	reads["target_side"] = unit["side"]
	reads["required_side"] = required_side
	if unit["side"] != required_side:
		return "target_other_side"
	reads["target_seated"] = seated(table, target)
	return "" if reads["target_seated"] else "target_off_field"
