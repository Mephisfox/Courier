class_name RH_ActualHealing
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Receipt][Rev: 1] Carry the recovery and attack uses adopted by one health write
## @GenChain: [Healing domain] -> (retain actual HP change and adopted sources) -> [Use consumption and delivery]
## @GenUnit: Return: HP write, reason and exact adopted contributions
## @Invariant: Authority: One completed healing write | LegalPath: Deliver the HP values recorded at commit | Never: Read a later HP balance

var source: String
var recipient: String
var before: int
var after: int
var reason: String
var adopted: Array[Dictionary]
var actual: int:
	get:
		return after - before


func _init(issuer: String, target: String, previous: int, current: int,
		uses: Array[Dictionary], explanation := "") -> void:
	source = issuer
	recipient = target
	before = previous
	after = current
	adopted = uses
	reason = explanation


func fields() -> Dictionary:
	if not reason.is_empty():
		return {"reason": reason, "actual": 0}
	return {"before": before, "after": after, "actual": actual}
