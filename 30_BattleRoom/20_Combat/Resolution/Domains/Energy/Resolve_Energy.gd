class_name Resolve_Energy
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Energy][Rev: 3] Decide every signed energy write on the current table
## @GenChain: [Recipient and signed request] -> (check eligibility, active veto and clamp) -> [Actual receipt]
## @GenUnit: Return: EC_EnergyWrite with requested, before, after and reason
## @Invariant: Authority: Energy balance | LegalPath: All combat writes query the same veto as cast admission | Never: Mutate charge or publish a fact

static func apply(run: BattleCandidate, recipient: String, amount: int) -> EC_EnergyWrite:
	if not BattleUnitState.alive(run.table, recipient):
		return EC_EnergyWrite.new(amount, 0, 0, "target_unavailable")
	var unit: Dictionary = run.table.units[recipient]
	var before: int = unit.energy
	var action_powers: Dictionary = run.action.powers if run.action != null else {}
	if OpOffer_NullifyOp.denies_energy(run.catalog, run.table, recipient, action_powers):
		return EC_EnergyWrite.new(amount, before, before, "operation_nullified")
	unit.energy = clampi(before + amount, 0, int(unit.max_energy))
	return EC_EnergyWrite.new(amount, before, unit.energy, "")
