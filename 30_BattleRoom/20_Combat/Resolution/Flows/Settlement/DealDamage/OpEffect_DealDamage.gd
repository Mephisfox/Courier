class_name OpEffect_DealDamage
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Effect][Rev: 1] Compose a single hit from the bound visit
## @GenChain: [Bound operation and visit] -> (prepare one settlement) -> [Task for execution control]
## @GenUnit: Return: One identified unit of work
## @Invariant: Authority: Operands for this verb | LegalPath: Enter the owning calculation | Never: Dispatch by skill or Power owner

const VISITS_UNITS := true
const DISTRIBUTION := "series"


static var spec_type: Script = OpDealDamage
const OPERAND_RANGES := {"power_percent": [0], "pose_damage": [0], "splash_power_percent": [0], "splash_pose_damage": [0]}


static func issue(run: BattleCandidate, effect: ES_BoundEffect, recipient: String, flank: bool, sequence: int) -> EX_Frame:
	var hit := Ctx_BindDamageRequest.bind(run, effect, recipient, flank, sequence)
	return FlowManager_DealDamage.task(run, hit)
