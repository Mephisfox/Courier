class_name BattleInsertionState
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][State][Rev: 2] Own the current playback identity and one FIFO of entry requests
## @GenChain: [Player gesture or ready counter] -> (remember requests in arrival order) -> [Next entry at a free handoff]
## @GenUnit: Return: Pending reservation membership and the active playback identity
## @Invariant: Authority: Persisted insertion state | LegalPath: Append on admission and pop once at entry


static func initialize(table: Dictionary) -> void:
	table.merge({"playback_id": "", "insertion_requests": []})


static func can_request_charge_turn(table: Dictionary, actor: String) -> bool:
	var unit: Dictionary = table.units.get(actor, {})
	return unit.get("side") == "ally" and BattleFormation.seated(table, actor) \
		and BattleUnitState.alive(table, actor) and BattleUnitState.charge_ready(unit) \
		and not insertion_reserved(table, "insertion", actor)


static func insertion_reserved(table: Dictionary, kind: String, actor: String = "") -> bool:
	for request: Dictionary in table["insertion_requests"]:
		if request["kind"] == kind and request.get("actor", "") == actor:
			return true
	return false


static func open_playback(table: Dictionary, action_id: String) -> void:
	table["playback_id"] = action_id + "/playback"


static func reserve(table: Dictionary, request: Dictionary) -> void:
	table["insertion_requests"].append(request)
