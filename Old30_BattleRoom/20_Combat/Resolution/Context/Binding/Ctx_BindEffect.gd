class_name Ctx_BindEffect
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Operation][Rev: 1] Bind a configured verb to operands supplied by its real issuer
## @GenChain: [Skill action or Power and published fields] -> (resolve target, amount and source) -> [ES_BoundEffect]
## @GenUnit: Return: One bound operation or a named skip reason
## @Invariant: Authority: Operand namespaces | LegalPath: Bind only identities provided at this application | Never: Choose the next visit or open a response


static func from_skill(spec: BattleOperationSpec, action: Ctx_ActionInstance,
		origin: Dictionary, stage: String) -> ES_BoundEffect:
	var names := {"action.actor": action.actor, "action.selected_target": action.selected_target}
	return _bind(spec, action.actor, names, {}, origin, stage)


static func from_response(run: BattleCandidate, spec: BattleOperationSpec, fact: Dictionary, power: Dictionary,
		origin: Dictionary, stage: String) -> ES_BoundEffect:
	var names := {"power.holder": power.holder, "power.source": power.source}
	if run.action != null:
		names["action.actor"] = run.action.actor
		names["action.selected_target"] = run.action.selected_target
	for operand: Variant in [spec.target, spec.arguments.get("source"), spec.arguments.get("amount")]:
		if operand is String and operand.begins_with("event."):
			var field: String = operand.trim_prefix("event.")
			if fact.has(field):
				names[operand] = fact[field]
	return _bind(spec, power.holder, names, power, origin, stage)


static func _bind(spec: BattleOperationSpec, issuer: String, names: Dictionary, power: Dictionary,
		origin: Dictionary, stage: String) -> ES_BoundEffect:
	var bound := ES_BoundEffect.new(spec, issuer, names.get(spec.target, ""), stage, origin)
	var amount: Variant = spec.arguments.get("amount", 0)
	if amount is String:
		amount = names.get(amount)
	if amount is int:
		bound.amount = amount
	else:
		bound.skip_reason = "amount_unavailable"
	if spec.op == "change_count":
		bound.power = power
	if spec.op == "request_damage":
		bound.damage_source = names.get(spec.arguments.get("source", "power.holder"), "")
		bound.requested_damage_percent = spec.arguments.power_percent
		if spec.arguments.get("per_layer", false):
			bound.requested_damage_percent *= int(power.layers)
	return bound


static func healing_percent(effect: ES_BoundEffect, flank: bool) -> int:
	return effect.spec.arguments["splash_power_percent" if flank else "power_percent"]


static func missing_energy(run: BattleCandidate, target: String) -> int:
	var unit: Dictionary = run.table.units[target]
	return int(unit.max_energy) - int(unit.energy)


static func temporary_power(effect: ES_BoundEffect) -> bool:
	return effect.spec.application == BattleOperationSpec.Application.BEFORE_UNTIL_ACTION_END
