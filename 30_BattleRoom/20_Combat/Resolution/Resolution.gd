class_name BattleResolution
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Execution][Rev: 2] Enter an admitted cast or an observed boundary
## @GenChain: [Progression] -> (enter root, await all due work) -> [RS_Result]
## @GenUnit: Return: Settlement status and outward Turn requests
## @Invariant: Authority: Root entry | LegalPath: Return to the original progress position | Never: Schedule the next Turn

static func cast_skill(run: BattleCandidate, admitted: CS_AdmittedCast) -> RS_Result:
	return run.execution.settle(run, FlowManager_CastSkill.task(run, admitted))


static func opening(run: BattleCandidate) -> RS_Result:
	return boundary(run, null)


static func boundary(run: BattleCandidate, entered: BD_Boundary) -> RS_Result:
	return run.execution.settle(run, FlowManager_Boundaries.task(run, entered))
