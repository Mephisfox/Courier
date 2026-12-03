class_name RS_Result
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][ResolutionResult][Rev: 1] Return one settlement to its progression handoff
## @GenChain: [Completed root task] -> (retain its error or accepted turn requests) -> [Progression]
## @GenUnit: Return: Root outcome with ordered requests on success
## @Invariant: Authority: This root's outgoing work | LegalPath: Hand requests to the caller after settlement | Never: Schedule a turn

var error: String
var turn_requests: Array[RS_TurnRequest] = []


func _init(reason: String = "", requests: Array[RS_TurnRequest] = []) -> void:
	error = reason
	if error.is_empty():
		turn_requests.assign(requests)
