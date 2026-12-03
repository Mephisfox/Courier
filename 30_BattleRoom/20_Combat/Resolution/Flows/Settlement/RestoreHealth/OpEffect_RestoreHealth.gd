class_name OpEffect_RestoreHealth
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Effect][Rev: 1] Issue the healing operation for one visited unit
## @GenChain: [Bound operation and visit] -> (prepare one settlement) -> [Task for execution control]
## @GenUnit: Return: One identified unit of work
## @Invariant: Authority: Operands for this verb | LegalPath: Enter the owning calculation | Never: Dispatch by skill or Power owner

const VISITS_UNITS := true
const DISTRIBUTION := "series"


static func valid(spec: BattleOperationSpec, _valid_value: Callable) -> bool:
	var configured := spec as OpRestoreHealth
	return configured != null and configured.power_percent >= 0 and configured.splash_power_percent >= 0


static func issue(run: BattleCandidate, effect: ES_BoundEffect, recipient: String, flank: bool, _sequence: int) -> EX_Frame:
	var percent := Ctx_BindEffect.healing_percent(effect, flank)
	return FlowManager_RestoreHealth.task(run, effect.source, recipient, percent, effect.stage)
