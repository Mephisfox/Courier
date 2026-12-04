class_name DD_Attack
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][AttackResult][Rev: 2] Carry one hit's attack reading and raw damage
## @GenChain: [Attack opening] -> (capture scaled damage) -> [Allocation and health formula]
## @GenUnit: Return: Raw health damage and traceable source contributions
## @Invariant: Authority: Attack formula result | LegalPath: Construct from the current hit opening | Never: Recalculate after spending

var reading: Dictionary
var amount: int

func _init(input: Dictionary, scaled: int) -> void:
	reading = input
	amount = scaled

func fields() -> Dictionary:
	return {"base_attack": reading.get("base"), "effective_attack": reading.get("value"),
		"attack_contributions": reading.get("contributions", [])}
