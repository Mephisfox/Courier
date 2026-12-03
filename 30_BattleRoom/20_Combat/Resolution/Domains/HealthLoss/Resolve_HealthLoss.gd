class_name Resolve_HealthLoss
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][HealthLoss][Rev: 1] Compute the post-debit life loss and commit the adopted result
## @GenChain: [Mitigation inputs and pending loss] -> (calculate rounded damage; commit actual HP) -> [Fixed loss receipt]
## @GenUnit: Return: Actual life transition and contributing Power reads
## @Invariant: Authority: Health-loss formula and write | LegalPath: Use the explicit recipient snapshot after every debit | Never: Publish responses or change Power charges

static func calculate(run: BattleCandidate, defense: Dictionary) -> Dictionary:
	var inputs: Dictionary = defense.inputs
	var calculation := _calculate(inputs, defense.limited_defense)
	var uses: Array[Dictionary] = calculation.adopted_defense_uses.duplicate()
	for modifier: Dictionary in calculation.modifiers:
		if modifier.before != modifier.after:
			uses.append(modifier)
	run.record("damage_calculation", "damage_calculated", inputs.merged(calculation, true))
	return {"pending": calculation.pending_damage, "uses": uses}

static func write(run: BattleCandidate, damage: DD_HitIdentity, share: DD_Share,
		energy: EC_ActualChange, calculated: Dictionary) -> DD_ShareResult:
	var unit: Dictionary = run.table.units[share.recipient]
	var hp_before: int = unit.hp
	var remaining := maxi(0, hp_before - int(calculated.pending))
	unit.hp = remaining
	var change := BattleUnitState.resource_values(unit).merged({
		"actual_damage": hp_before - remaining, "actual_pose_damage": -energy.actual,
		"defeated": hp_before > 0 and remaining == 0, "pending_damage": calculated.pending})
	var fields := damage.request_fields().merged(share.fields()).merged(change)
	run.record("damage_applied", "damage_written", fields.merged({
		"before": {"energy": energy.energy_before, "charge": energy.charge_before, "hp": hp_before},
		"after": {"energy": energy.energy_after, "charge": energy.charge_after, "hp": remaining}}))
	return DD_ShareResult.new(share, energy, fields, calculated.uses)

static func _calculate(inputs: Dictionary, limited_defense: Array) -> Dictionary:
	var energy: int = inputs["remaining_energy"]
	var tier := 1
	if energy == 0:
		tier = 3
	elif energy <= int(inputs["max_energy"]) - energy:
		tier = 2
	var defense: int = inputs["effective_defense"]
	var amount := _after_defense(inputs["base_damage"], tier, defense)
	var adopted: Array[Dictionary] = []
	for offer: Dictionary in limited_defense:
		if _after_defense(inputs["base_damage"], tier, offer.attribute_without_instance) != amount:
			adopted.append(offer)
	var received_percent := 100
	for modifier: Dictionary in inputs["modifiers"]:
		received_percent += int(modifier.value) - 100
	var base := amount
	amount = floori(float(base) * maxi(0, received_percent) / 100.0)
	var applied: Array[Dictionary] = []
	for modifier: Dictionary in inputs["modifiers"]:
		var without := maxi(0, received_percent - (int(modifier.value) - 100))
		var without_amount := floori(float(base) * without / 100.0)
		applied.append(modifier.merged({"percent": modifier.value, "before": without_amount, "after": amount}))
	return {"multiplier_numerator": tier, "multiplier_denominator": 3,
		"defense_multiplier": 100.0 / (100.0 + defense), "adopted_defense_uses": adopted,
		"modifiers": applied, "pending_damage": amount}


static func _after_defense(raw: int, tier: int, defense: int) -> int:
	return floori(float(raw) * tier * 100.0 / (3.0 * (100.0 + defense)))
