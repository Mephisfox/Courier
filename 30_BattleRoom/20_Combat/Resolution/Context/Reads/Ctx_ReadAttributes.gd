class_name Ctx_ReadAttributes
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][ContextRead][Rev: 6] Read current attributes and their mounted modifiers
## @GenChain: [Current candidate, holder, action identity and requested input] -> (read applicable instances and conditions in order) -> [Detached input with contributing sources]
## @GenUnit: Return: Base value, effective value and sources
## @Invariant: Authority: Current reads only | LegalPath: Called at the consuming stage's read boundary | Never: Write combat state or cache across writes

static func attribute(run: BattleCandidate, holder: String, field: String, opening: Dictionary) -> Dictionary:
	var unit: Dictionary = run.table["units"].get(holder, {})
	var base: int = unit.get(field, 0)
	var offers := Ctx_ReadPowerContributions.at_opening(run, holder, run.current_action_id(), opening)
	var total := base
	for offer in offers:
		total += int(offer.value) * int(offer.layers)
	return {"base": base, "value": maxi(0, total), "contributions": Ctx_ReadPowerContributions.by_layer(offers)}
