class_name OpEffect_ChangeCharge
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Effect][Rev: 1] Apply the signed charge change of a skill or a responding Power
## @GenChain: [Bound operation and visit] -> (prepare one settlement) -> [Task for execution control]
## @GenUnit: Return: One identified unit of work
## @Invariant: Authority: Operands for this verb | LegalPath: Enter the owning calculation | Never: Dispatch by skill or Power owner

const VISITS_UNITS := true
const DISTRIBUTION := "series"


static func valid(spec: BattleOperationSpec, _valid_value: Callable) -> bool:
	var configured := spec as OpChangeCharge
	return configured != null


static func issue(run: BattleCandidate, effect: ES_BoundEffect, recipient: String, _flank: bool, _sequence: int) -> EX_Frame:
	return EX_Frame.leaf(&"change_charge", func():
		return Resolve_Charge.change(run, recipient, effect.amount, effect.stage))
