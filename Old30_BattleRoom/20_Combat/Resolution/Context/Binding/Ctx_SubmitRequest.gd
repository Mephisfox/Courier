class_name Ctx_SubmitRequest
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Operation][Rev: 1] Issue requests with the concrete participants bound by Content
## @GenChain: [Bound skill, turn or damage request] -> (capture current cause and submit to its receiver) -> [Request identity]
## @GenUnit: Return: Submitted request or ineligible participant
## @Invariant: Authority: Authored request operands | LegalPath: Request receivers own admission at delivery | Never: Open a turn or execute a requested skill here


static func follow_up(run: BattleCandidate, actor: String, skill: BattleSkill, target: String, stage: String) -> Dictionary:
	var request := FU_Request.new(actor, skill.id, target, run.operation_source, run.current_action_id())
	var pending := run.requests.pending_actions()
	run.requests.enqueue_action(run, stage, request)
	return {"outcome": "request", "request": request.fields(), "changes": {
		"pending_actions": {"before": pending, "after": run.requests.pending_actions()}}}


static func personal_turn(run: BattleCandidate, actor: String, stage: String) -> Dictionary:
	return {"outcome": "request", "changes": {"request": run.requests.enqueue_regular_turn(run, actor, stage)}}


static func turn_damage(run: BattleCandidate, source: String, target: String, percent: int, stage: String) -> Dictionary:
	if not run.table["units"].has(source) or not BattleUnitState.alive(run.table, target):
		return {"reason": "source_or_target_unavailable"}
	var request := DD_Request.for_turn(source, target, percent, run.operation_source)
	run.requests.enqueue_turn_damage(run, stage, request)
	return {"outcome": "request", "request": request.fields()}
