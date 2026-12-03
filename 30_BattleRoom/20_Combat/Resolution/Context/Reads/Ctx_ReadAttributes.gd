class_name Ctx_ReadAttributes
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][ContextRead][Rev: 4] Read current attributes and identify what each limited-use instance adds to the value
## @GenChain: [Current candidate, holder, action identity and requested input] -> (read applicable instances and conditions in order) -> [Detached input with contributing sources]
## @GenUnit: Return: Effective attribute and limited-use candidate identities
## @Invariant: Authority: Current reads only | LegalPath: Called at the consuming stage's read boundary | Never: Write combat state or cache across writes

const ATTACK_BONUS := "attack_bonus"
const DEFENSE_BONUS := "defense_bonus"
const CONTRIBUTIONS := {
	ATTACK_BONUS: {"type": TYPE_INT, "use_scopes": ["none", "damage", "action"]},
	DEFENSE_BONUS: {"type": TYPE_INT, "use_scopes": ["none", "damage", "action"]},
}


static func attribute(run: BattleCandidate, holder: String, field: String, eligible_uses: Array) -> Dictionary:
	var unit: Dictionary = run.table["units"].get(holder, {})
	var base: int = unit.get(field, 0)
	var key := ATTACK_BONUS if field == "base_attack" else DEFENSE_BONUS
	var offers := Ctx_ReadPowerContributions.at_opening(run, holder, run.current_action_id(), key).filter(
		func(read: Dictionary): return read.use_scope in eligible_uses)
	var ordered := Ctx_ReadPowerContributions.in_key_order(offers)
	var total := base
	for offer in ordered:
		total += int(offer.value) * int(offer.layers)
	var limited: Array[Dictionary] = []
	for offer in ordered:
		if offer.use_scope != "none" and offer.power_ownership == "unit":
			var without := maxi(0, total - int(offer.value) * int(offer.layers))
			limited.append(offer.merged({"attribute_without_instance": without}))
	return {"base": base, "value": maxi(0, total),
		"contributions": Ctx_ReadPowerContributions.by_layer(ordered), "limited_uses": limited}
