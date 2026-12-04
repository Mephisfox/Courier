class_name RH_AttackInput
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][HealingInput][Rev: 1] Carry the healer's effective attack and contributing instances
## @GenChain: [Healing-source attribute read] -> (retain value and provenance) -> [Healing formula]
## @GenUnit: Return: Attack and source contributions from the same read
## @Invariant: Authority: Input to one heal | LegalPath: Read attack once for this recipient visit | Never: Reuse damage scaling

var value: int
var reading: Dictionary


func _init(attribute: Dictionary) -> void:
	reading = attribute
	value = attribute.value
