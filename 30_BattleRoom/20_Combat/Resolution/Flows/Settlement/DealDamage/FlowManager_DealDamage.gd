class_name FlowManager_DealDamage
extends EX_Frame
## @GenDomain: [30_BattleRoom][Combat][DealDamage][Rev: 2] Settle all shares and synchronously deliver the facts of one hit
## @GenChain: [One hit] -> (contact, allocate, debit all, write all life, consume, publish, respond) -> [Completed hit identity]
## @GenUnit: Return: DD_HitIdentity after all nested tasks finish, null for an unavailable target
## @Invariant: Authority: Order within this hit | LegalPath: Life takes DD_PaidShare after the complete debit pass | Never: Compute a domain's share or formula

var run: BattleCandidate
var request: DD_Request
var damage: DD_HitIdentity
var attack: DD_Attack
var participants: Array[DD_Share] = []
var energy_pass := Flow_DamageSettlement.EnergyPass.new()
var share_index := 0
var losses: Array[DD_ShareResult] = []
var facts: Array[PR_PublishedFact] = []
var fact_index := 0
var defeated: Array[Dictionary] = []
var whole_fields: Dictionary


static func task(candidate: BattleCandidate, hit: DD_Request) -> EX_Frame:
	var frame := FlowManager_DealDamage.new()
	frame.run = candidate
	frame.request = hit
	return frame.start(&"deal_damage", frame._contact)


func _contact() -> void:
	damage = Flow_DamageSettlement.begin(run, request)
	if damage == null:
		finish()
		return
	var contact := Flow_DamageFacts.contact(run, damage)
	if contact == null:
		advance(_allocate)
	else:
		call_child(FlowManager_PowerResponses.task(run, contact), _allocate)


func _allocate() -> void:
	attack = Resolve_Attack.for_hit(run, damage)
	var allocations := ResolveManager_Allocation.settle(run, damage, attack)
	for adopted in Flow_DamageSettlement.covered(allocations):
		Resolve_ConsumePower.spend_layer(run, adopted.guard_contribution, "damage_allocation", adopted.correlation(damage))
	participants = Flow_DamageSettlement.participating(allocations)
	advance(_next_debit)


func _next_debit() -> void:
	if share_index == participants.size():
		advance(_settle_life)
		return
	var share := participants[share_index]
	call_child(FlowManager_EnergyChange.task(run, request.source, share.recipient,
		share.energy_delta(), "energy_damage_applied", false), _receive_debit)


func _receive_debit() -> void:
	if energy_pass.accept(run, damage, participants[share_index], returned as EC_ActualChange):
		share_index += 1
		advance(_next_debit)


func _settle_life() -> void:
	var paid := energy_pass.complete(run, participants)
	for share in paid:
		var loss := ResolveManager_HealthLoss.settle(run, damage, attack, share)
		if not run.failure.is_empty():
			return
		losses.append(loss)
	for adopted in Flow_DamageSettlement.adopted_uses(losses, attack):
		Resolve_ConsumePower.spend_hit_use(run, adopted, "damage_applied")
	advance(_freeze_shares)


func _freeze_shares() -> void:
	for loss in losses:
		Flow_DamageFacts.record_hit(run, loss)
		var energy := Flow_EnergyConsequences.publish(run, loss.energy, loss.share.id)
		if energy != null:
			facts.append(energy)
		var health := Flow_DamageFacts.health_lost(run, loss)
		if health != null:
			run.enter_event(health.fields.event_id)
			UltimateCounter.on_health_lost(run, health.fields)
			run.end_event()
			facts.append(health)
	defeated = Flow_DamageFacts.defeats(losses)
	for defeat in defeated:
		facts.append(Ctx_FactRecorder.publish(run, Flow_DamageFacts.UNIT_DEFEATED, defeat))
	advance(_next_fact)


func _next_fact() -> void:
	if fact_index == facts.size():
		advance(_whole_hit)
		return
	var next := facts[fact_index]
	fact_index += 1
	call_child(FlowManager_PowerResponses.task(run, next), _next_fact)


func _whole_hit() -> void:
	whole_fields = Flow_DamageFacts.whole(damage, losses)
	var published := Ctx_FactRecorder.publish(run, Flow_DamageFacts.DAMAGE_FINISHED, whole_fields)
	call_child(FlowManager_PowerResponses.task(run, published), _complete_hit)


func _complete_hit() -> void:
	Flow_DamageFacts.finish(run, whole_fields, defeated)
	finish(damage)


func leave() -> void:
	if damage != null:
		run.end_damage()
	super.leave()
