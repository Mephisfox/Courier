@tool
class_name Ctx_OpOpenings
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Openings][Rev: 1] Expose the exact attachments owned by cast, facts and domains
## @GenChain: [Opening and verb] -> (query its owning contract) -> [Same implementation for editor, load and runtime]
## @GenUnit: Return: A declared implementation or an unavailable placement
## @Invariant: Authority: Read-only projection | LegalPath: Reference the actual point's declarations | Never: Supply a fallback operation or order

static var FORMULAS: Array[Script]:
	get:
		return [OpStat_ModifyAttack, OpStat_ModifyDefense, OpStat_ModifyDamageTaken,
			OpStat_ModifyHealingReceived, OpOffer_ShareDamage, OpOffer_NullifyOp]


static func formula(timing: String) -> Script:
	for implementation: Script in FORMULAS:
		if implementation.OPENING.event == timing:
			return implementation
	return null


static func binding(timing: String, verb: String) -> Script:
	if timing == "on_cast":
		return Flow_CastOpenings.binding(verb)
	var provider := formula(timing)
	if provider != null:
		return provider if provider.OPENING.verb == verb else null
	var point := Ctx_FactContractIndex.get_contract(timing)
	return point.get("operations", {}).get(verb)


static func timings(verb: String, owner: String) -> PackedStringArray:
	var result := PackedStringArray()
	if owner != "power" and Flow_CastOpenings.binding(verb) != null:
		result.append("on_cast")
	if owner != "skill":
		for provider: Script in FORMULAS:
			if provider.OPENING.verb == verb:
				result.append(provider.OPENING.event)
		for point: Dictionary in Ctx_FactContractIndex.CONTRACTS.values() + Flow_BoundaryFacts.CONTRACTS.values():
			if point.operations.has(verb):
				result.append(point.event)
	return result


static func targets(timing: String) -> PackedStringArray:
	if timing == "on_cast":
		return PackedStringArray(["action.actor", "action.selected_target"])
	var provider := formula(timing)
	if provider != null:
		return PackedStringArray([provider.OPENING.target])
	var point := Ctx_FactContractIndex.get_contract(timing)
	if point.is_empty():
		return PackedStringArray()
	var result := PackedStringArray(["power.holder", "power.source"])
	if Ctx_FactContractIndex.provides_identity(point, "action"):
		result.append_array(["action.actor", "action.selected_target"])
	for field: String in point.fields:
		var path := "event." + field
		if path in Ctx_ConditionEvaluator.UNIT_REFS:
			result.append(path)
	return result
