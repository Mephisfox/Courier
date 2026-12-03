class_name EC_ChargeChange
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Receipt][Rev: 1] Carry the actual charge transition
## @GenChain: [Charge domain] -> (retain actual limits and balance) -> [Payment, energy or effect]
## @GenUnit: Return: Charge before/after or unavailable reason
## @Invariant: Authority: Completed charge write | LegalPath: Read the committed candidate values | Never: Grant charge

var before: int
var after: int
var reason: String

var actual: int:
	get:
		return after - before


func _init(previous: int, current: int, explanation := "") -> void:
	before = previous
	after = current
	reason = explanation


func fields() -> Dictionary:
	if not reason.is_empty():
		return {"actual": 0, "reason": reason}
	return {"before": before, "after": after, "actual": actual}
