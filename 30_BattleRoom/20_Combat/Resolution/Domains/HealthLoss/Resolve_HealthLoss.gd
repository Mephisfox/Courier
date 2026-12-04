class_name Resolve_HealthLoss
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][HealthLoss][Rev: 1] Compute the post-debit life loss and commit the adopted result
## @GenChain: [Mitigation inputs and pending loss] -> (calculate rounded damage; commit actual HP) -> [Fixed loss receipt]
## @GenUnit: Return: Actual life transition and contributing Power reads
## @Invariant: Authority: Health-loss formula and write | LegalPath: Use the explicit recipient snapshot after every debit | Never: Publish responses or change Power charges

static func calculate(run: BattleCandidate, inputs: Dictionary) -> int:
	var energy: int = inputs.remaining_energy
	var tier := 1
	if energy == 0:
		tier = 3
	elif energy <= int(inputs.max_energy) - energy:
		tier = 2
	var defense: int = inputs.effective_defense
	var base := floori(float(int(inputs.base_damage)) * tier * 100.0 / (3.0 * (100.0 + defense)))
	var received_percent := 100
	for modifier: Dictionary in inputs.modifiers:
		received_percent += int(modifier.value) - 100
	var pending := floori(float(base) * maxi(0, received_percent) / 100.0)
	run.record("damage_calculation", "damage_calculated", inputs.merged({
		"multiplier_numerator": tier, "multiplier_denominator": 3, "defense_multiplier": 100.0 / (100.0 + defense),
		"received_percent": maxi(0, received_percent), "pending_damage": pending}))
	return pending

static func write(run: BattleCandidate, damage: DD_HitIdentity, share: DD_Share,
		energy: EC_ActualChange, pending: int) -> DD_ShareResult:
	var unit: Dictionary = run.table.units[share.recipient]
	var hp_before: int = unit.hp
	var remaining := maxi(0, hp_before - pending)
	unit.hp = remaining
	var change := BattleUnitState.resource_values(unit).merged({
		"actual_damage": hp_before - remaining, "actual_pose_damage": -energy.actual,
		"defeated": hp_before > 0 and remaining == 0, "pending_damage": pending})
	var fields := damage.request_fields().merged(share.fields()).merged(change)
	run.record("damage_applied", "damage_written", fields.merged({
		"before": {"energy": energy.energy_before, "charge": energy.charge_before, "hp": hp_before},
		"after": {"energy": energy.energy_after, "charge": energy.charge_after, "hp": remaining}}))
	return DD_ShareResult.new(share, energy, fields)
