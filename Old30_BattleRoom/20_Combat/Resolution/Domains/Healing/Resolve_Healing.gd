class_name Resolve_Healing
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Rule][Rev: 1] Restore HP and attribute the adopted attack uses
## @GenChain: [Attack, multipliers and current missing HP] -> (round, clamp, adopt and write) -> [RH_ActualHealing]
## @GenUnit: Return: Actual recovery and adopted instances
## @Invariant: Authority: Healing formula and HP write | LegalPath: Re-evaluate limited contributions against the actual clamped recovery | Never: Consume the adopted Power before this write

static func available(run: BattleCandidate, recipient: String) -> bool:
	return BattleUnitState.alive(run.table, recipient)


static func attack(run: BattleCandidate, source: String) -> Dictionary:
	return Ctx_ReadAttributes.attribute(run, source, "base_attack", ["none", "action"])


static func write(run: BattleCandidate, source: String, recipient: String, power_percent: int,
		attribute: Dictionary, multipliers: Array[Dictionary]) -> RH_ActualHealing:
	var unit: Dictionary = run.table.units[recipient]
	var hp: int = unit.hp
	var missing: int = unit.max_hp - hp
	var actual := _restored(attribute.value, power_percent, multipliers, missing)
	var adopted: Array[Dictionary] = []
	for offer: Dictionary in attribute.limited_uses:
		if _restored(offer.attribute_without_instance, power_percent, multipliers, missing) != actual:
			adopted.append(offer)
	unit.hp = hp + actual
	var receipt := RH_ActualHealing.new(source, recipient, hp, unit.hp, adopted)
	run.record("healing", "healing_calculated", receipt.fields().merged({"source": source,
		"recipient": recipient, "attack": attribute, "coefficient_percent": power_percent, "multipliers": multipliers}))
	return receipt


static func _restored(attack_value: int, percent: int, multipliers: Array[Dictionary], missing: int) -> int:
	var amount := float(attack_value) * percent / 100.0
	for contribution in multipliers:
		amount *= float(contribution.value) / 100.0
	return mini(missing, roundi(amount))
