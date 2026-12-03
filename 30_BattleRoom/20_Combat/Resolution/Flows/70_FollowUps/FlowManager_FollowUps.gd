class_name FlowManager_FollowUps
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Flow][Rev: 1] Deliver queued skills at the enclosing boundary
## @GenChain: [Boundary returns] -> (take, admit, settle, close) -> [Queue drained or failed candidate]
## @GenUnit: Return: Control after all granted follow-ups
## @Invariant: Authority: Timing and order of deferred actions | LegalPath: Await current cast before dequeue | Never: Admit a skill here


static func settle(run: BattleCandidate) -> void:
	var order := 0
	while run.failure.is_empty():
		var request := Flow_RecheckSkill.next_request(run)
		if request == null:
			run.requests.finish_action_delivery()
			return
		if not Flow_RecheckSkill.begin(run, request):
			return
		order += 1
		if Flow_RecheckSkill.admitted(run, request, order):
			FlowManager_CastSkill.use(run)
		run.end_action()
