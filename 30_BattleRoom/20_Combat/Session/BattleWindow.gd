class_name BattleWindow
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Window][Rev: 5] Describe the published action, playback, reserve or terminal window
## @GenChain: [Published progression state] -> (capture the execution identity and choices of the open window) -> [Published input, playback or terminal handoff]
## @GenUnit: Return: Detached action, playback, last chance or terminal window
## @Invariant: Authority: Identity of a published opportunity | LegalPath: Read eligibility from Progression | Never: Advance a turn by creating a window

var kind: String
var side: String
var table_id: String
var step: int
var round_id: String
var turn_id: String
var turn_ids: Dictionary = {}
var playback_id: String
var allows_insertions: bool
var actors: Array
var replacement_choices: Array


func _init(table: Dictionary, window_kind: String, control_side: String,
		action_actors: Array = [], choices: Array = []) -> void:
	kind = window_kind
	side = control_side
	table_id = table.get("table_id", "")
	step = table.get("step", 0)
	round_id = table.get("round_id", "")
	turn_id = BattleTurnState.turn_id(table)
	playback_id = table.get("playback_id", "")
	allows_insertions = kind == "action" or kind == "playback"
	actors = action_actors.duplicate()
	for actor: String in actors:
		turn_ids[actor] = BattleTurnState.for_actor(table, actor).get("id", "")
	replacement_choices = choices.duplicate()


func to_dictionary() -> Dictionary:
	return {"kind": kind, "side": side, "table_id": table_id, "step": step, "round_id": round_id,
		"turn_id": turn_id, "turn_ids": turn_ids.duplicate(), "playback_id": playback_id,
		"allows_insertions": allows_insertions, "actors": actors.duplicate(),
		"replacement_choices": replacement_choices.duplicate()}
