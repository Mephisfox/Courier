class_name OpEffect_ApplyPower
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Effect][Rev: 1] Hand the selected definition to power installation
## @GenChain: [Bound operation and visit] -> (prepare one settlement) -> [Task for execution control]
## @GenUnit: Return: One identified unit of work
## @Invariant: Authority: Operands for this verb | LegalPath: Enter the owning calculation | Never: Dispatch by skill or Power owner

const VISITS_UNITS := true
const DISTRIBUTION := "group"


static func valid(spec: BattleOperationSpec, _valid_value: Callable) -> bool:
	var configured := spec as OpApplyPower
	return configured != null and configured.power != null and configured.cast_placement in ["before", "after"]


static func issue(run: BattleCandidate, effect: ES_BoundEffect, recipient: String, _flank: bool, _sequence: int) -> EX_Frame:
	var definition := effect.spec.linked_resource() as BattlePowerDefinition
	return FlowManager_PowerLifecycle.application_task(run, effect.source, recipient, definition, effect.stage, definition.ownership == "action")
