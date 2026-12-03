class_name DD_Attack
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][AttackResult][Rev: 1] Carry the amount and exact limited inputs adopted by the attack formula
## @GenChain: [Attack opening] -> (scale and adopt limited sources) -> [Allocation and Power spending]
## @GenUnit: Return: Raw health damage and traceable source contributions
## @Invariant: Authority: Attack formula result | LegalPath: Construct from the current hit opening | Never: Recalculate after spending

var reading: Dictionary
var amount: int
var adopted: Array[Dictionary]

func _init(input: Dictionary, scaled: int, uses: Array[Dictionary]) -> void:
	reading = input
	amount = scaled
	adopted = uses

func fields() -> Dictionary:
	return {"base_attack": reading.get("base"), "effective_attack": reading.get("value"),
		"attack_contributions": reading.get("contributions", [])}
