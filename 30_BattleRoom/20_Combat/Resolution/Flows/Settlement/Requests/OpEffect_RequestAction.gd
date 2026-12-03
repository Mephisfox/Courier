class_name OpEffect_RequestAction
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Effect][Rev: 1] Issue a deferred skill request at its real source
## @GenChain: [Bound operation and visit] -> (prepare one settlement) -> [Task for execution control]
## @GenUnit: Return: One identified unit of work
## @Invariant: Authority: Operands for this verb | LegalPath: Enter the owning calculation | Never: Dispatch by skill or Power owner

const VISITS_UNITS := false
const DISTRIBUTION := "single"


static func valid(spec: BattleOperationSpec, _valid_value: Callable) -> bool:
	var configured := spec as OpRequestAction
	return configured != null and configured.skill != null and not configured.skill.is_ultimate()


static func issue(run: BattleCandidate, effect: ES_BoundEffect, recipient: String, _flank: bool, _sequence: int) -> EX_Frame:
	return EX_Frame.leaf(&"request_action", func():
		var skill := effect.spec.linked_resource() as BattleSkill
		var request := FU_Request.new(effect.source, skill.id, recipient, run.operation_source, run.current_action_id())
		run.execution.submit_action(run, effect.stage, request)
		return {"outcome": "request", "request": request.fields()})
