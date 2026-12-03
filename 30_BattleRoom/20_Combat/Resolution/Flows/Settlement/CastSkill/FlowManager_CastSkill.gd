class_name FlowManager_CastSkill
extends EX_Frame
## @GenDomain: [30_BattleRoom][Combat][Settlement][Rev: 3] Settle payment, fixed cast slots and action cleanup before authorizing follow-ups
## @GenChain: [Admitted cast] -> (pay, await facts, run slots, retire action, deliver due work) -> [Outer handoff]
## @GenUnit: Return: Completed action or failure of the candidate
## @Invariant: Authority: Cast order | LegalPath: Pay in full before opening the action | Never: Guess placement from ownership

var run: BattleCandidate
var admitted: CS_AdmittedCast
var payment: Flow_CastPayment
var energy: EC_ActualChange
var deliver_followups := false


static func task(candidate: BattleCandidate, input: CS_AdmittedCast, deliver := true) -> EX_Frame:
	var frame := FlowManager_CastSkill.new()
	frame.run = candidate
	frame.admitted = input
	frame.deliver_followups = deliver
	return frame.start(&"cast_skill", frame.pay)


static func effects_task(candidate: BattleCandidate, skill: BattleSkill) -> EX_Frame:
	var frame := CastSlots.new()
	frame.run = candidate
	frame.skill = skill
	return frame.start(&"cast_body", frame.next_slot)


func pay() -> void:
	if admitted == null or admitted.action == null or run.action != admitted.action:
		run.failure = "施放输入与当前获准行动不符"
		return
	payment = Flow_CastPayment.read(run)
	if payment == null:
		return
	var error := Flow_CastPayment.resource_error(run.catalog, run.table, payment.action.actor,
		payment.action.payment, payment.action.powers)
	if not error.is_empty():
		run.failure = error
		return
	if payment.pays_charge():
		var paid := Resolve_Charge.change(run, payment.action.actor, payment.charge_delta, "action_start")
		if paid.actual != payment.charge_delta:
			run.failure = "施放充能实付不足"
			return
	call_child(FlowManager_EnergyChange.task(run, payment.action.actor, payment.action.actor,
		payment.energy_delta, "action_start", false), energy_paid)


func energy_paid() -> void:
	energy = returned as EC_ActualChange
	if energy == null or energy.actual != payment.energy_delta:
		run.failure = "施放精力实付不足"
		return
	payment.book(run, energy)
	var fact := Flow_EnergyConsequences.publish(run, energy, "")
	call_child(FlowManager_PowerResponses.task(run, fact), start_action)


func start_action() -> void:
	var fact := Flow_ActionFacts.started(run, payment, energy)
	call_child(FlowManager_PowerResponses.task(run, fact), cast_body)


func cast_body() -> void:
	call_child(effects_task(run, payment.skill), open_finish)


func open_finish() -> void:
	var fact := Flow_ActionFacts.finished(run, admitted.action)
	call_child(FlowManager_PowerResponses.task(run, fact), close_action)


func close_action() -> void:
	Resolve_ConsumePower.finish_action(run, admitted.action.id)
	Resolve_ActionPowers.retire(run, admitted.action, "action_finish")
	run.end_action()
	if deliver_followups:
		call_child(FlowManager_FollowUps.task(run), finish_cast)
	else:
		finish_cast()


func finish_cast() -> void:
	finish()


func leave() -> void:
	if admitted != null and admitted.action != null and run.action == admitted.action:
		run.end_action()
	super.leave()


class CastSlots extends EX_Frame:
	var run: BattleCandidate
	var skill: BattleSkill
	var slots := Flow_CastOpenings.STEPS
	var slot_index := 0
	var positions := PackedInt32Array()
	var position_index := 0
	var slot: String

	func next_slot() -> void:
		if slot_index == slots.size():
			finish()
			return
		slot = slots[slot_index]
		slot_index += 1
		positions = Flow_CastOpenings.indices(skill, slot)
		position_index = 0
		advance(next_effect)

	func next_effect() -> void:
		if position_index == positions.size():
			advance(next_slot)
			return
		var index := positions[position_index]
		position_index += 1
		var spec := skill.effects[index]
		var origin := {"kind": "skill", "skill_id": skill.id, "skill_path": skill.resource_path,
			"action_id": run.action.id, "effect_index": index + 1}
		run.record("action_effect", "skill_effect_started", origin.merged({"operation": spec.op,
			"target": spec.target, "phase": slot, "selected_target": run.action.selected_target}))
		var bound := Ctx_BindEffect.from_skill(spec, run.action, origin, "action_effect")
		call_child(FlowManager_EffectSeries.task(run, bound), next_effect)
