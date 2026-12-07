class_name OpEffect_ChangeEnergy
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Effect][Rev: 1] Submit a signed resource request
## @GenChain: [Bound operation and visit] -> (prepare one settlement) -> [Task for execution control]
## @GenUnit: Return: One identified unit of work
## @Invariant: Authority: Operands for this verb | LegalPath: Enter the owning calculation | Never: Dispatch by skill or Power owner

const VISITS_UNITS := true
const DISTRIBUTION := "series"


static var spec_type: Script = OpChangeEnergy


static func issue(run: BattleCandidate, effect: ES_BoundEffect, recipient: String, _flank: bool, _sequence: int) -> EX_Frame:
	return FlowManager_EnergyChange.task(run, effect.source, recipient, effect.amount, effect.stage,
		FlowManager_EnergyChange.Delivery.BY_ENERGY_FLOW)
