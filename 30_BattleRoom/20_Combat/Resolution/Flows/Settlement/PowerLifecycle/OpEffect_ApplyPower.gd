class_name OpEffect_ApplyPower
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Effect][Rev: 1] Hand the selected definition to power installation
## @GenChain: [Bound operation and visit] -> (prepare one settlement) -> [Task for execution control]
## @GenUnit: Return: One identified unit of work
## @Invariant: Authority: Operands for this verb | LegalPath: Enter the owning calculation | Never: Dispatch by skill or Power owner

const VISITS_UNITS := true
const DISTRIBUTION := "group"


static var spec_type: Script = OpApplyPower
const OPERAND_CHOICES := {"cast_placement": ["before", "after"]}


static func operand_error(spec: OpApplyPower) -> String:
	return "power 需要引用 Power 定义" if spec.power == null else ""


static func issue(run: BattleCandidate, effect: ES_BoundEffect, recipient: String, _flank: bool, _sequence: int) -> EX_Frame:
	var definition := effect.spec.linked_resource() as BattlePowerDefinition
	return FlowManager_PowerLifecycle.application_task(run, effect.source, recipient, definition, effect.stage)
