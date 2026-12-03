class_name FlowManager_EffectSeries
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Composition][Rev: 1] Settle configured effects in segment, visit and synchronous-return order
## @GenChain: [Bound skill or response effect] -> (take one segment and one visit, call its actual owner, wait for return) -> [Completed effect]
## @GenUnit: Return: Per-operation audit under the restored parent cause | SafeOverflow: Stop issuing visits on candidate failure
## @Invariant: Authority: Visit order and verb dispatch | LegalPath: Link typed operands to named production functions | Never: Interpret formation, RNG or eligibility here


static func execute(run: BattleCandidate, effect: ES_BoundEffect) -> Dictionary:
	var report := Flow_EffectReport.new(run, effect)
	var sequence := 0
	if effect.skip_reason.is_empty():
		for segment in range(1, Flow_EffectTargets.segment_count(effect) + 1):
			var targets := Flow_EffectTargets.new(run, effect)
			var visit := targets.next(run)
			while visit != null:
				sequence += 1
				report.enter_visit(run, segment, visit, sequence)
				var fields := {"reason": "target_unavailable"}
				if visit.available:
					fields = _settle_visit(run, effect, visit, sequence)
				report.leave_visit(run, segment, visit, fields)
				if not run.failure.is_empty():
					return report.finish(run)
				visit = targets.next(run)
	return report.finish(run)


static func _settle_visit(run: BattleCandidate, effect: ES_BoundEffect, visit: Flow_EffectTargets.Visit,
		sequence: int) -> Dictionary:
	match effect.spec.op:
		"deal_damage":
			var hit := Ctx_BindDamageRequest.bind(run, effect, visit.recipient, visit.flank, sequence)
			return {"damage_id": FlowManager_DealDamage.settle(run, hit)}
		"restore_health":
			var percent := Ctx_BindEffect.healing_percent(effect, visit.flank)
			return FlowManager_RestoreHealth.restore(run, effect.source, visit.recipient, percent, effect.stage).fields()
		"change_energy":
			return FlowManager_EnergyChange.change(run, effect.source, visit.recipient, effect.amount, effect.stage).fields()
		"refill_energy":
			var amount := Ctx_BindEffect.missing_energy(run, visit.recipient)
			return FlowManager_EnergyChange.change(run, effect.source, visit.recipient, amount, effect.stage).fields()
		"apply_power":
			return ResolveManager_PowerLifecycle.apply(run, effect.source, visit.recipient, effect.spec.referenced_resource,
				effect.stage, Ctx_BindEffect.temporary_power(effect)).fields()
		"ensure_charge":
			return Resolve_Charge.ensure(run, visit.recipient, effect.amount, effect.stage).fields()
		"change_count":
			return Resolve_ChangePowerCount.change(run, effect.power, effect.amount, effect.stage).fields()
		"request_action":
			return Ctx_SubmitRequest.follow_up(run, effect.source, effect.spec.referenced_resource, visit.recipient, effect.stage)
		"request_turn":
			return Ctx_SubmitRequest.personal_turn(run, visit.recipient, effect.stage)
		"request_damage":
			return Ctx_SubmitRequest.turn_damage(run, effect.damage_source, visit.recipient, effect.requested_damage_percent, effect.stage)
	run.failure = "未获准的操作 %s" % effect.spec.op
	return {}
