class_name Resolve_ScaleAttack
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][AttackFormula][Rev: 1] Scale attack and identify the exact sources that changed rounding
## @GenChain: [Attribute and coefficient] -> (scale and compare excluding each limited source) -> [Attack result]
## @GenUnit: Return: Raw damage and adopted contributions
## @Invariant: Authority: Raw attack formula | LegalPath: Use one fixed opening for all comparisons | Never: Write Power charges

static func apply(run: BattleCandidate, damage: DD_HitIdentity, reading: Dictionary) -> DD_Attack:
	var percent := damage.request.power_percent
	var adopted: Array[Dictionary] = []
	var amount := 0
	if not reading.is_empty():
		amount = _scaled_attack(reading.value, percent)
		for offer: Dictionary in reading.limited_uses:
			if _scaled_attack(offer.attribute_without_instance, percent) != amount:
				adopted.append(offer)
	var attack := DD_Attack.new(reading, amount, adopted)
	run.record("damage_inputs", "damage_inputs_prepared", damage.request_fields().merged(attack.fields()).merged({
		"base_damage": amount, "base_pose_damage": damage.request.pose_damage, "adopted_attack_uses": adopted}))
	return attack

static func _scaled_attack(attack: int, percent: int) -> int:
	return roundi(float(attack * percent) / 100.0)
