class_name FlowManager_PowerResponses
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Flow][Rev: 1] Connect a published fact to admitted synchronous effects
## @GenChain: [Published fact] -> (capture, order, recheck, claim, execute, return) -> [Producer resumes]
## @GenUnit: Return: Control after this fact and all nested responses
## @Invariant: Authority: Synchronous response order | LegalPath: Recheck each captured instance at its turn | Never: Select targets or interpret conditions here


static func respond(run: BattleCandidate, fact: PR_PublishedFact) -> void:
	if fact == null or not run.failure.is_empty():
		return
	run.enter_event(fact.fields.event_id)
	var captured := Flow_ResponseParticipants.capture(run, fact.contract, fact.fields)
	for participant in Flow_ResponseParticipants.ordered(captured):
		var admitted := Flow_ResponseAdmission.recheck(run, fact, participant)
		if admitted == null or not Flow_ResponseAdmission.conditions_pass(run, fact, admitted):
			continue
		if not Flow_ResponseAdmission.claim(run, fact, admitted):
			break
		for index in admitted.reaction.operations.size():
			var origin := Flow_ResponseAdmission.origin(run, fact, admitted, index)
			var effect := Ctx_BindEffect.from_response(run, admitted.reaction.operations[index],
				fact.fields, admitted.power, origin, fact.contract.stage)
			FlowManager_EffectSeries.execute(run, effect)
			if not run.failure.is_empty():
				break
		run.end_response()
		if not run.failure.is_empty():
			break
	run.end_event()
