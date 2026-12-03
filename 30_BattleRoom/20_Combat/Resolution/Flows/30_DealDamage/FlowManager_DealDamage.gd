class_name FlowManager_DealDamage
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][FlowOrder][Rev: 1] Own contact, attack, allocation, energy, life, adopted costs and delivery for one hit
## @GenChain: [Bound damage request] -> (connect complete domains and synchronously settle published facts) -> [Return to enclosing effect or automatic boundary]
## @GenUnit: Return: Hit identity on success, empty for skipped or failed hit
## @Invariant: Authority: Order of one hit | LegalPath: Finish all energy debits before the first life calculation | Never: Interpret a unit, formula, Power or formation rule

static func settle(run: BattleCandidate, request: DD_Request) -> String:
	if not run.failure.is_empty():
		return ""
	var damage := Flow_DamageSettlement.begin(run, request)
	if damage == null:
		return ""
	_settle_admitted(run, damage)
	return Flow_DamageSettlement.finish(run, damage)

static func _settle_admitted(run: BattleCandidate, damage: DD_HitIdentity) -> void:
	var contact := Flow_DamageFacts.contact(run, damage)
	FlowManager_PowerResponses.respond(run, contact)
	if not run.failure.is_empty():
		return
	var attack := ResolveManager_Attack.settle(run, damage)
	var allocations := ResolveManager_Allocation.settle(run, damage, attack)
	for allocation in Flow_DamageSettlement.covered(allocations):
		Resolve_ConsumePower.spend_layer(run, allocation.guard_contribution, "damage_allocation", allocation.correlation(damage))

	var participants := Flow_DamageSettlement.participating(allocations)
	var debits := Flow_DamageSettlement.EnergyPass.new()
	for share in participants:
		var receipt := FlowManager_EnergyChange.settle(run, damage.request.source, share.recipient,
			share.energy_delta(), "energy_damage_applied")
		if not run.failure.is_empty():
			return
		if not debits.accept(run, damage, share, receipt):
			return
	var paid := debits.complete(run, participants)
	if not run.failure.is_empty():
		return
	var losses: Array[DD_ShareResult] = []
	for share in paid:
		var loss := ResolveManager_HealthLoss.settle(run, damage, attack, share)
		if not run.failure.is_empty():
			return
		losses.append(loss)

	for saved in Flow_DamageSettlement.substitutions(losses):
		Resolve_ConsumePower.spend_layer(run, saved.survival, "damage_applied", saved.fields)
	for source in Flow_DamageSettlement.adopted_uses(losses, attack):
		Resolve_ConsumePower.spend_hit_use(run, source, "damage_applied")
	_deliver(run, damage, losses)

static func _deliver(run: BattleCandidate, damage: DD_HitIdentity, losses: Array[DD_ShareResult]) -> void:
	var facts: Array[PR_PublishedFact] = []
	for loss in losses:
		Flow_DamageFacts.record_hit(run, loss)
		var energy := FlowManager_EnergyChange.publish(run, loss.energy, loss.share.id)
		if energy != null:
			facts.append(energy)
		var health := Flow_DamageFacts.health_lost(run, loss)
		if health != null:
			facts.append(health)
	var defeated := Flow_DamageFacts.defeats(losses)
	for defeat in defeated:
		facts.append(Ctx_FactRecorder.publish(run, Flow_DamageFacts.UNIT_DEFEATED, defeat))
	for fact in facts:
		FlowManager_PowerResponses.respond(run, fact)
		if not run.failure.is_empty():
			return
	var total := Flow_DamageFacts.whole(damage, losses)
	var whole := Ctx_FactRecorder.publish(run, Flow_DamageFacts.DAMAGE_FINISHED, total)
	FlowManager_PowerResponses.respond(run, whole)
	if run.failure.is_empty():
		Flow_DamageFacts.finish(run, total, defeated)
