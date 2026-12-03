class_name BattleUpdate
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Update][Rev: 4] Carry one identified attempt outcome to scene and playback
## @GenChain: [Publication, reservation or failed attempt] -> (detach states, projected options and ordered records) -> [Next opportunity, playback facts and ObserverWindow trace]
## @GenUnit: Return: Committed transition or identified failure trace
## @Invariant: Authority: Output of one submission | LegalPath: Populate facts only on commit | Never: Share a mutable table with the session

var previous: Dictionary
var state: Dictionary
var window: BattleWindow
var kind := "publication"
var status := "committed"
var attempt_id: String
var command_id: String
var player_options := {}
var facts: Array[Dictionary] = []
var trace: Array[Dictionary] = []
var error: String


func to_dictionary() -> Dictionary:
	var envelope := {"kind": kind, "status": status, "attempt_id": attempt_id, "command_id": command_id,
		"trace": trace.duplicate(true)}
	if not error.is_empty():
		envelope["error"] = error
	else:
		envelope.merge({"previous": previous.duplicate(true), "state": state.duplicate(true),
			"window": window.to_dictionary(), "player_options": player_options.duplicate(true),
			"facts": facts.duplicate(true)})
	return envelope
