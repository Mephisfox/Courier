class_name RH_ActualHealing
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Receipt][Rev: 2] Carry the recovery from one health write
## @GenChain: [Healing domain] -> (retain actual HP change) -> [Healing fact]
## @GenUnit: Return: HP write or skip reason
## @Invariant: Authority: One completed healing write | LegalPath: Deliver the HP values recorded at commit | Never: Read a later HP balance

var source: String
var recipient: String
var before: int
var after: int
var reason: String
var actual: int:
	get:
		return after - before


func _init(issuer: String, target: String, previous: int, current: int, explanation := "") -> void:
	source = issuer
	recipient = target
	before = previous
	after = current
	reason = explanation


func fields() -> Dictionary:
	if not reason.is_empty():
		return {"reason": reason, "actual": 0}
	return {"before": before, "after": after, "actual": actual}
