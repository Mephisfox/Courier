class_name BattleInsertionState
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][State][Rev: 1] Own playback identity, reservations and captured continuations
## @GenChain: [Active playback and its reservations] -> (capture its FIFO and closing Turn) -> [Resumable parent window]
## @GenUnit: Return: Reservation membership and the saved playback identity
## @Invariant: Authority: Persisted insertion state | LegalPath: Capture the identified Turn on completion | Never: Execute an insertion


static func initialize(table: Dictionary) -> void:
	table.merge({"playback_id": "", "insertion_requests": [], "playback_continuations": []})


static func insertion_reserved(table: Dictionary, kind: String, actor: String = "") -> bool:
	for request: Dictionary in table["insertion_requests"]:
		if request["kind"] == kind and request.get("actor", "") == actor:
			return true
	for continuation: Dictionary in table["playback_continuations"]:
		for request: Dictionary in continuation["requests"]:
			if request["kind"] == kind and request.get("actor", "") == actor:
				return true
	return false


static func open_playback(table: Dictionary, action_id: String) -> void:
	table["playback_id"] = action_id + "/playback"


static func reserve(table: Dictionary, request: Dictionary) -> void:
	table["insertion_requests"].append(request)


static func capture_playback(table: Dictionary) -> String:
	var playback_id: String = table["playback_id"]
	var turn := BattleTurnState.active(table)
	table["playback_continuations"].append({
		"playback_id": playback_id,
		"finish_turn_id": turn["id"] if turn.get("kind") == BattleTurnState.INSERTED else "",
		"requests": table["insertion_requests"],
	})
	table["playback_id"] = ""
	table["insertion_requests"] = []
	return playback_id
