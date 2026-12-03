class_name OpEffect_RequestTurn
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Effect][Rev: 1] Issue a personal Turn request for the outer handoff
## @GenChain: [Bound operation and visit] -> (prepare one settlement) -> [Task for execution control]
## @GenUnit: Return: One identified unit of work
## @Invariant: Authority: Operands for this verb | LegalPath: Enter the owning calculation | Never: Dispatch by skill or Power owner

const VISITS_UNITS := false
const DISTRIBUTION := "single"


static func valid(spec: BattleOperationSpec, _valid_value: Callable) -> bool:
	var configured := spec as OpRequestTurn
	return configured != null


static func issue(run: BattleCandidate, effect: ES_BoundEffect, recipient: String, _flank: bool, _sequence: int) -> EX_Frame:
	return EX_Frame.leaf(&"request_turn", func():
		return run.execution.submit_turn(run, recipient, effect.stage, run.operation_source))
