class_name FlowManager_CastSkill
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Composition][Rev: 1] Connect payment, configured effects and completion of an admitted cast
## @GenChain: [Admitted skill] -> (pay, account, allow responses, run effect timings, retire action uses) -> [Closed action and deferred follow-ups]
## @GenUnit: Return: Control after the last synchronous response | SafeOverflow: Stop issuing work when a child fails
## @Invariant: Authority: Cast topology | LegalPath: Open each declared response after its owner's write | Never: Determine costs, eligibility, targets or Power uses here


static func settle(run: BattleCandidate) -> void:
	use(run)
	if not run.failure.is_empty():
		return
	run.end_action()
	FlowManager_FollowUps.settle(run)


static func use(run: BattleCandidate) -> void:
	var payment := Flow_CastPayment.read(run)
	if payment == null:
		return
	if payment.pays_charge():
		Resolve_Charge.change(run, payment.action.actor, payment.charge_delta, "action_start")
		if not run.failure.is_empty():
			return
	var energy := FlowManager_EnergyChange.settle(run, payment.action.actor, payment.action.actor, payment.energy_delta, "action_start")
	if not run.failure.is_empty():
		return
	payment.book(run, energy)
	Resolve_ConsumePower.mark_action_uses(run, payment.action.actor, payment.uses, "action_start")
	FlowManager_EnergyChange.deliver(run, energy)
	if not run.failure.is_empty():
		return
	var started := Flow_ActionFacts.started(run, payment, energy)
	FlowManager_PowerResponses.respond(run, started)
	if not run.failure.is_empty():
		return
	effects(run, payment.skill)
	if not run.failure.is_empty():
		return
	var finished := Flow_ActionFacts.finished(run, payment.action)
	FlowManager_PowerResponses.respond(run, finished)
	if not run.failure.is_empty():
		return
	Resolve_ConsumePower.finish_action(run, payment.action.id)
	Resolve_ActionPowers.retire(run, payment.action, "action_finish")


static func effects(run: BattleCandidate, skill: BattleSkill) -> void:
	for point: Flow_SkillEffects.Point in [Flow_SkillEffects.Point.BEFORE_EFFECTS, Flow_SkillEffects.Point.EFFECTS,
			Flow_SkillEffects.Point.AFTER_EFFECTS, Flow_SkillEffects.Point.TURN_REQUESTS]:
		for index in Flow_SkillEffects.indices(skill, point):
			var effect := Flow_SkillEffects.bind(run, skill, index, point)
			FlowManager_EffectSeries.execute(run, effect)
			if not run.failure.is_empty():
				return
