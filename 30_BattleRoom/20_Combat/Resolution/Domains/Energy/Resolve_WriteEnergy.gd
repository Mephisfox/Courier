class_name Resolve_WriteEnergy
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Rule][Rev: 1] Clamp signed energy at the current recipient
## @GenChain: [Recipient, request and applicable restrictions] -> (validate life and clamp write) -> [EC_EnergyWrite]
## @GenUnit: Return: Signed receipt including a zero change
## @Invariant: Authority: Energy balance | LegalPath: Write once on the candidate | Never: Read or credit charge

static func apply(run: BattleCandidate, recipient: String, amount: int,
		blocks: Array[Dictionary]) -> EC_EnergyWrite:
	if not BattleUnitState.alive(run.table, recipient):
		return EC_EnergyWrite.new(amount, 0, 0, "target_unavailable", [])
	var unit: Dictionary = run.table.units[recipient]
	var before: int = unit.energy
	if not blocks.is_empty():
		return EC_EnergyWrite.new(amount, before, before, Hook_EnergyRecovery.RECOVERY_BLOCKED, blocks)
	unit.energy = before + clampi(amount, -before, int(unit.max_energy) - before)
	return EC_EnergyWrite.new(amount, before, unit.energy, "", blocks)
