class_name Ctx_FactContractIndex
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Facts][Rev: 4] Index contracts declared by faction, personal and resolution stages
## @GenChain: [Stage-owned contracts] -> (look up by authored event ID) -> [Fields, scopes and identity guarantees for response validation]
## @GenUnit: Return: The same declaration passed by its stage at dispatch
## @Invariant: Authority: Index of event declarations | LegalPath: Reference the stage's own contract | Never: Duplicate fields or permissions here

static var CONTRACTS: Dictionary:
	get:
		return {
			Flow_ActionFacts.STARTED["event"]: Flow_ActionFacts.STARTED,
			Flow_ActionFacts.FINISHED["event"]: Flow_ActionFacts.FINISHED,
			Flow_DamageFacts.HIT_CONFIRMED["event"]: Flow_DamageFacts.HIT_CONFIRMED,
			Flow_DamageFacts.HEALTH_LOST["event"]: Flow_DamageFacts.HEALTH_LOST,
			Flow_DamageFacts.UNIT_DEFEATED["event"]: Flow_DamageFacts.UNIT_DEFEATED,
			Flow_DamageFacts.DAMAGE_FINISHED["event"]: Flow_DamageFacts.DAMAGE_FINISHED,
			Flow_EnergyConsequences.CONTRACT["event"]: Flow_EnergyConsequences.CONTRACT,
			Flow_PowerLifecycle.CONTRACT["event"]: Flow_PowerLifecycle.CONTRACT,
			Flow_HealingFact.CONTRACT["event"]: Flow_HealingFact.CONTRACT,
		}


static func get_contract(event: String) -> Dictionary:
	if Flow_BoundaryFacts.CONTRACTS.has(event):
		return Flow_BoundaryFacts.CONTRACTS[event]
	return CONTRACTS.get(event, {})


static func provides_identity(contract: Dictionary, identity: String) -> bool:
	var identities: Dictionary = contract["identities"]
	return identity in identities["required"] or identity in identities.get("conditional", [])


static func scopes(contract: Dictionary) -> Array:
	return contract.get("scopes", ["source", "target", "field", "field_and_reserve"])


static func spending(contract: Dictionary) -> PackedStringArray:
	return PackedStringArray(contract.get("spending", ["none", "triggered"]))
