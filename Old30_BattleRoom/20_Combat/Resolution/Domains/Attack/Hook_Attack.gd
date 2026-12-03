class_name Hook_Attack
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][AttackOpening][Rev: 1] Read the current source attribute at hit entry
## @GenChain: [Bound hit] -> (read eligible attack sources) -> [Attribute for this hit]
## @GenUnit: Return: Current effective attack and limited sources
## @Invariant: Authority: Attack opening | LegalPath: Read the current source only for an attack-based hit | Never: Spend contributions

static func read(run: BattleCandidate, damage: DD_HitIdentity) -> Dictionary:
	if damage.request.power_percent <= 0:
		return {}
	return Ctx_ReadAttributes.attribute(run, damage.request.source, "base_attack", ["none", "damage", "action"])
