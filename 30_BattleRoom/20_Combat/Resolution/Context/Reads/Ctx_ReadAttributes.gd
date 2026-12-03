class_name Ctx_ReadAttributes
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][ContextRead][Rev: 5] Read current attributes and identify what each limited-use instance adds to the value
## @GenChain: [Current candidate, holder, action identity and requested input] -> (read applicable instances and conditions in order) -> [Detached input with contributing sources]
## @GenUnit: Return: Effective attribute and limited-use candidate identities
## @Invariant: Authority: Current reads only | LegalPath: Called at the consuming stage's read boundary | Never: Write combat state or cache across writes

static func attribute(run: BattleCandidate, holder: String, field: String, eligible_uses: Array) -> Dictionary:
	var unit: Dictionary = run.table["units"].get(holder, {})
	var base: int = unit.get(field, 0)
	var opening := "read_attack" if field == "base_attack" else "read_defense"
	var offers := Ctx_ReadPowerContributions.at_opening(run, holder, run.current_action_id(), opening).filter(
		func(read: Dictionary): return read.use_scope in eligible_uses)
	var total := base
	for offer in offers:
		total += int(offer.value) * int(offer.layers)
	var limited: Array[Dictionary] = []
	for offer in offers:
		if offer.use_scope != "none" and offer.power_ownership == "unit":
			var without := maxi(0, total - int(offer.value) * int(offer.layers))
			limited.append(offer.merged({"attribute_without_instance": without}))
	return {"base": base, "value": maxi(0, total),
		"contributions": Ctx_ReadPowerContributions.by_layer(offers), "limited_uses": limited}
