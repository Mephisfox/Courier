class_name FlowManager_PowerResponses
extends EX_Frame
## @GenDomain: [30_BattleRoom][Combat][Settlement][Rev: 4] Resolve one frozen fact against its captured participants
## @GenChain: [Published fact] -> (recheck the mount, bind the effect, confirm a required target, claim, spend, await effect) -> [Parent resumes]
## @GenUnit: Return: All eligible synchronous responses completed
## @Invariant: Authority: Response eligibility and costs | LegalPath: Bind the accepted effect before its last layer disappears | Never: Open a producer's fact

var run: BattleCandidate
var fact: PR_PublishedFact
var participants: Array[Dictionary]
var index := 0
var entered_event := false
var entered_response := false


static func task(candidate: BattleCandidate, published: PR_PublishedFact) -> EX_Frame:
	var frame := FlowManager_PowerResponses.new()
	frame.run = candidate
	frame.fact = published
	return frame.start(&"power_response", frame.open_fact)


func open_fact() -> void:
	if fact == null:
		finish()
		return
	run.enter_event(fact.fields.event_id)
	entered_event = true
	participants = Flow_ResponseParticipants.capture(run, fact.contract, fact.fields)
	advance(next_participant)


func next_participant() -> void:
	if index == participants.size():
		finish()
		return
	var participant := participants[index]
	index += 1
	var admitted := Flow_ResponseAdmission.recheck(run, fact, participant)
	if admitted == null or not Flow_ResponseAdmission.conditions_pass(run, fact, admitted):
		advance(next_participant)
		return
	var origin := Flow_ResponseAdmission.origin(run, fact, admitted, participant.reaction_index)
	var effect := Ctx_BindEffect.from_response(run, admitted.reaction, fact.fields, admitted.power, origin, fact.contract.stage)
	if effect.visits_units() and not Flow_EffectTargets.has_unit_target(run.table, effect):
		run.record(fact.contract.stage, "reaction_ineligible", admitted.info.merged({
			"reason": "target_unavailable", "target_selector": effect.spec.target, "effect_target": effect.target}))
		advance(next_participant)
		return
	if not run.begin_response(admitted.info):
		finish()
		return
	entered_response = true
	Resolve_ConsumePower.claim_trigger(run, admitted, fact.contract.stage)
	if admitted.reaction.spend_when == "triggered":
		var cost := admitted.info.merged({"spend_layers": admitted.reaction.spend_layers})
		Resolve_ConsumePower.spend_layer(run, cost, fact.contract.stage, origin)
	call_child(FlowManager_EffectSeries.task(run, effect), response_settled)


func response_settled() -> void:
	run.end_response()
	entered_response = false
	advance(next_participant)


func leave() -> void:
	if entered_response:
		run.end_response()
	if entered_event:
		run.end_event()
	super.leave()
