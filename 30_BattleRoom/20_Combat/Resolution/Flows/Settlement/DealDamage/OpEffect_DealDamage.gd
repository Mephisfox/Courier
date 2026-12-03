class_name OpEffect_DealDamage
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Effect][Rev: 1] Compose a single hit from the bound visit
## @GenChain: [Bound operation and visit] -> (prepare one settlement) -> [Task for execution control]
## @GenUnit: Return: One identified unit of work
## @Invariant: Authority: Operands for this verb | LegalPath: Enter the owning calculation | Never: Dispatch by skill or Power owner

const VISITS_UNITS := true
const DISTRIBUTION := "series"


static func valid(spec: BattleOperationSpec, _valid_value: Callable) -> bool:
	var configured := spec as OpDealDamage
	return configured != null and configured.power_percent >= 0 and configured.pose_damage >= 0 and configured.splash_power_percent >= 0 and configured.splash_pose_damage >= 0


static func issue(run: BattleCandidate, effect: ES_BoundEffect, recipient: String, flank: bool, sequence: int) -> EX_Frame:
	var hit := Ctx_BindDamageRequest.bind(run, effect, recipient, flank, sequence)
	return FlowManager_DealDamage.task(run, hit)
