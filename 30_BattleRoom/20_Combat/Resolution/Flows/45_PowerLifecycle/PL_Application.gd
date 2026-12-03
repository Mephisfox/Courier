class_name PL_Application
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Receipt][Rev: 1] Describe the outcome of attempting to mount one Power
## @GenChain: [Power application] -> (capture tags, eligibility and actual attachment) -> [Effect audit]
## @GenUnit: Return: Applied attachment or precise rejection
## @Invariant: Authority: Power application receipt | LegalPath: Project the recorded write and matching immunities | Never: Reconsult the live mount

var reason: String
var tags: PackedStringArray
var immunities: Array[Dictionary]
var attachment: Dictionary


func _init(explanation: String, power_tags: PackedStringArray, matches: Array[Dictionary],
		change: Dictionary = {}) -> void:
	reason = explanation
	tags = power_tags
	immunities = matches
	attachment = change


func fields() -> Dictionary:
	var reads := {"power_tags": tags, "power_immunity": immunities}
	if not reason.is_empty():
		if not immunities.is_empty():
			return {"reason": reason, "reads": reads}
		return {"reason": reason}
	return {"outcome": "write", "changes": {"power": attachment}, "reads": reads}
