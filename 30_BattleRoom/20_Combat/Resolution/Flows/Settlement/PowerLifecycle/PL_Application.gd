class_name PL_Application
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Receipt][Rev: 1] Describe the outcome of attempting to mount one Power
## @GenChain: [Power application] -> (capture power types, eligibility and actual attachment) -> [Effect audit]
## @GenUnit: Return: Applied attachment or precise rejection
## @Invariant: Authority: Power application receipt | LegalPath: Project the recorded write and incoming classification | Never: Reconsult the live mount

var reason: String
var power_type: PackedStringArray
var attachment: Dictionary


func _init(explanation: String, incoming_types: PackedStringArray, change: Dictionary = {}) -> void:
	reason = explanation
	power_type = incoming_types
	attachment = change


func fields() -> Dictionary:
	if not reason.is_empty():
		return {"reason": reason}
	return {"outcome": "write", "changes": {"power": attachment}, "reads": {"power_type": power_type}}
