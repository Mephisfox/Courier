class_name ResolveManager_Attack
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][DomainOrder][Rev: 1] Connect the attack opening to its scaling rule
## @GenChain: [Hit source] -> (read attack, pass to scaling) -> [Allocation input]
## @GenUnit: Return: Attack result from the two connected steps
## @Invariant: Authority: Attack-domain order | LegalPath: Pass the current opening into the formula | Never: Inspect Power or unit state

static func settle(run: BattleCandidate, damage: DD_HitIdentity) -> DD_Attack:
	var reading := Hook_Attack.read(run, damage)
	return Resolve_ScaleAttack.apply(run, damage, reading)
