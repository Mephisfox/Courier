class_name Flow_RecheckSkill
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][FollowUp][Rev: 1] Admit queued selections against the current window and payment
## @GenChain: [Pending request] -> (inspect identity, budget and current targets) -> [Accepted payment or skip]
## @GenUnit: Return: Admission at delivery
## @Invariant: Authority: Deferred admission | LegalPath: Consult skill eligibility for the active action | Never: Use the submitting turn to authorize payment


static func next_request(run: BattleCandidate) -> FU_Request:
	if run.requests.pending_actions() == 0:
		return null
	return run.requests.take_next_action(run, "derived_actions")


static func begin(run: BattleCandidate, request: FU_Request) -> bool:
	var fields := request.fields()
	if not run.admit_follow_up(fields):
		return false
	run.begin_action(fields)
	return true


static func admitted(run: BattleCandidate, request: FU_Request, order: int) -> bool:
	var checked := SkillActionValidator.new(run.catalog).check_start(run.table, run.action)
	var reason: String = checked.error
	var result := {"request": request.fields(), "request_id": request.request_id, "order": order,
		"accepted": reason.is_empty(), "reason": reason, "action": run.action.event_fields()}
	if checked.has("payment"):
		result.payment = checked.payment
	run.record("derived_actions", "request_checked", result)
	if reason.is_empty():
		run.action.payment = checked.payment
	return reason.is_empty()
