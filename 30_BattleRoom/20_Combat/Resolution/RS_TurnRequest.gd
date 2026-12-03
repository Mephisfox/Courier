class_name RS_TurnRequest
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][TurnRequest][Rev: 1] Identify one requested additional personal turn
## @GenChain: [Bound turn request] -> (retain actor and producing operation) -> [Eligibility at the progression handoff]
## @GenUnit: Return: Stable actor, request identity and originating operation
## @Invariant: Authority: Request operands | LegalPath: Read eligibility at delivery | Never: Grant the requested turn

var actor: String
var request_id: String
var source: Dictionary


func _init(recipient: String, identity: String, origin: Dictionary) -> void:
	actor = recipient
	request_id = identity
	source = origin.duplicate(true)


func fields() -> Dictionary:
	return {"actor": actor, "request_id": request_id, "source": source.duplicate(true)}
