class_name EC_ActualChange
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Receipt][Rev: 1] Correlate one energy write with its associated charge write
## @GenChain: [Settled energy and charge] -> (retain both receipts) -> [Payment, hit or immediate delivery]
## @GenUnit: Return: Actual energy loss/gain and charge transition
## @Invariant: Authority: Resource change delivered by the energy flow | LegalPath: Retain the two exact writes | Never: Read current balances at delayed publication

var source: String
var recipient: String
var stage: String
var energy: EC_EnergyWrite
var charge: EC_ChargeChange
var actual: int:
	get:
		return energy.actual
var energy_before: int:
	get:
		return energy.before
var energy_after: int:
	get:
		return energy.after
var charge_before: int:
	get:
		return charge.before
var charge_after: int:
	get:
		return charge.after


func _init(issuer: String, holder: String, write_stage: String,
		energy_write: EC_EnergyWrite, charge_write: EC_ChargeChange) -> void:
	source = issuer
	recipient = holder
	stage = write_stage
	energy = energy_write
	charge = charge_write


func fields() -> Dictionary:
	return {"requested": energy.requested, "actual": actual, "reason": energy.reason,
		"recovery_blocks": energy.recovery_blocks,
		"before": {"energy": energy_before, "charge": charge_before},
		"after": {"energy": energy_after, "charge": charge_after}}
