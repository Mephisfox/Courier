class_name EC_EnergyWrite
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Receipt][Rev: 1] Capture one signed energy write
## @GenChain: [Energy domain] -> (capture clamped change and restrictions) -> [Resource consequences]
## @GenUnit: Return: Signed before/after values and reason
## @Invariant: Authority: Energy write receipt | LegalPath: Construct from the authoritative write | Never: Change the recipient

var requested: int
var before: int
var after: int
var reason: String
var recovery_blocks: Array[Dictionary]

var actual: int:
	get:
		return after - before


func _init(amount: int, previous: int, current: int, explanation: String, restrictions: Array[Dictionary]) -> void:
	requested = amount
	before = previous
	after = current
	reason = explanation
	recovery_blocks = restrictions
