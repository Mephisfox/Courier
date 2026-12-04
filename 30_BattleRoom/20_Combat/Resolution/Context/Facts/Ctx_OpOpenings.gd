@tool
class_name Ctx_OpOpenings
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Openings][Rev: 1] Expose the exact attachments owned by cast, facts and domains
## @GenChain: [Opening and verb] -> (query its owning contract) -> [Same implementation for editor, load and runtime]
## @GenUnit: Return: The implementation and legal spending modes for one placement, or an empty binding
## @Invariant: Authority: Read-only projection | LegalPath: Reference the actual point's declarations | Never: Supply a fallback operation or order

static var FORMULAS: Dictionary:
	get:
		return {
			Resolve_Attack.OPENING.event: Resolve_Attack.OPENING,
			Hook_DamageTaken.DEFENSE.event: Hook_DamageTaken.DEFENSE,
			Hook_DamageTaken.MITIGATION.event: Hook_DamageTaken.MITIGATION,
			Resolve_Healing.OPENING.event: Resolve_Healing.OPENING,
			Hook_Allocation.OPENING.event: Hook_Allocation.OPENING,
		}


static func binding(timing: String, verb: String) -> Dictionary:
	if timing == "on_cast":
		var cast := Flow_CastOpenings.binding(verb)
		return {} if cast == null else {"implementation": cast, "spending": ["none"]}
	var formula: Dictionary = FORMULAS.get(timing, {})
	if not formula.is_empty():
		return formula.operations.get(verb, {})
	var point := Ctx_FactContractIndex.get_contract(timing)
	var effect: Script = point.get("operations", {}).get(verb)
	if effect == null:
		return {}
	return {"implementation": effect, "spending": Ctx_FactContractIndex.spending(point)}


static func timings(verb: String, owner: String) -> PackedStringArray:
	var result := PackedStringArray()
	if owner != "power" and Flow_CastOpenings.binding(verb) != null:
		result.append("on_cast")
	if owner != "skill":
		for point: Dictionary in FORMULAS.values():
			if point.operations.has(verb):
				result.append(point.event)
		for point: Dictionary in Ctx_FactContractIndex.CONTRACTS.values() + Flow_BoundaryFacts.CONTRACTS.values():
			if point.operations.has(verb):
				result.append(point.event)
	return result


static func targets(timing: String) -> PackedStringArray:
	if timing == "on_cast":
		return PackedStringArray(["action.actor", "action.selected_target"])
	if FORMULAS.has(timing):
		return PackedStringArray([FORMULAS[timing].target])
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
