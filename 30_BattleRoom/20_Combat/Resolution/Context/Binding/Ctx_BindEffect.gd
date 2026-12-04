class_name Ctx_BindEffect
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Operation][Rev: 2] Bind a configured verb to operands supplied by its real issuer
## @GenChain: [Skill action or Power and published fields] -> (resolve target, amount and source) -> [ES_BoundEffect]
## @GenUnit: Return: One bound operation or a named skip reason
## @Invariant: Authority: Operand namespaces | LegalPath: Bind only identities provided at this application | Never: Choose the next visit or open a response


static func from_skill(spec: BattleOperationSpec, action: Ctx_ActionInstance,
		origin: Dictionary, stage: String) -> ES_BoundEffect:
	var names := {"action.actor": action.actor, "action.selected_target": action.selected_target}
	return _bind(spec, action.actor, names, origin, stage)


static func from_response(run: BattleCandidate, spec: BattleOperationSpec, fact: Dictionary, power: Dictionary,
		origin: Dictionary, stage: String) -> ES_BoundEffect:
	var names := {"power.holder": power.holder, "power.source": power.source}
	if run.action != null:
		names["action.actor"] = run.action.actor
		names["action.selected_target"] = run.action.selected_target
	for operand: Variant in [spec.target, spec.operands().get("amount")]:
		if operand is String and operand.begins_with("event."):
			var field: String = operand.trim_prefix("event.")
			if fact.has(field):
				names[operand] = fact[field]
	return _bind(spec, power.holder, names, origin, stage)


static func _bind(spec: BattleOperationSpec, issuer: String, names: Dictionary,
		origin: Dictionary, stage: String) -> ES_BoundEffect:
	var bound := ES_BoundEffect.new(spec, issuer, names.get(spec.target, ""), stage, origin)
	bound.implementation = Ctx_OpOpenings.binding(spec.timing, spec.op).get("implementation")
	if bound.implementation == null:
		bound.skip_reason = "unavailable_opening"
		return bound
	var amount: Variant = spec.operands().get("amount", 0)
	if amount is String:
		amount = names.get(amount)
	if amount is int:
		bound.amount = amount
	else:
		bound.skip_reason = "amount_unavailable"
	return bound


static func healing_percent(effect: ES_BoundEffect, flank: bool) -> int:
	return effect.spec.operands()["splash_power_percent" if flank else "power_percent"]
