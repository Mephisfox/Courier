class_name Resolve_Charge
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Rule][Rev: 1] Write the bounded charge balance
## @GenChain: [Delta or guaranteed minimum] -> (check life and bound charge) -> [Exact charge receipt]
## @GenUnit: Return: Actual change with optional presentation snapshot
## @Invariant: Authority: Charge balance | LegalPath: Apply energy credit from actual energy; record independent changes once | Never: Alter energy

static func add(run: BattleCandidate, recipient: String, amount: int) -> EC_ChargeChange:
	if not BattleUnitState.alive(run.table, recipient):
		return EC_ChargeChange.new(0, 0, "target_defeated_or_missing")
	var unit: Dictionary = run.table.units[recipient]
	return _write(unit, int(unit.charge) + amount)


static func change(run: BattleCandidate, recipient: String, amount: int, stage: String) -> EC_ChargeChange:
	var receipt := add(run, recipient, amount)
	_record(run, recipient, receipt, stage)
	return receipt


static func ensure(run: BattleCandidate, recipient: String, minimum: int, stage: String) -> EC_ChargeChange:
	if not BattleUnitState.alive(run.table, recipient):
		return EC_ChargeChange.new(0, 0, "target_defeated_or_missing")
	var unit: Dictionary = run.table.units[recipient]
	var receipt := _write(unit, maxi(unit.charge, minimum))
	_record(run, recipient, receipt, stage)
	return receipt


static func _write(unit: Dictionary, wanted: int) -> EC_ChargeChange:
	var before: int = unit.charge
	unit.charge = clampi(wanted, 0, BattleResourceScale.MAX_CHARGE)
	return EC_ChargeChange.new(before, unit.charge)


static func _record(run: BattleCandidate, recipient: String, change_receipt: EC_ChargeChange, stage: String) -> void:
	if change_receipt.actual != 0:
		run.add_resource_fact(run.table.units[recipient], stage)
