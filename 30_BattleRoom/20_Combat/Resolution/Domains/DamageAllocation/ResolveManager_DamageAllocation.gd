class_name ResolveManager_DamageAllocation
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][DomainOrder][Rev: 1] Connect eligible protection offers to the share calculation
## @GenChain: [Attack result] -> (read allocation offers, pass to splitter) -> [Resource and life shares]
## @GenUnit: Return: Ordered allocations
## @Invariant: Authority: Allocation-domain order | LegalPath: Pass one set of offers to the splitter | Never: Read formation directly

static func settle(run: BattleCandidate, damage: DD_HitIdentity, attack: DD_Attack) -> Array[DD_Share]:
	var offers := Hook_DamageAllocation.read(run, damage)
	return Resolve_DamageAllocation.split(run, damage, attack, offers)
