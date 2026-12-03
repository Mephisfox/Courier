class_name ResolveManager_HealthLoss
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][DomainOrder][Rev: 1] Connect the health-loss openings, formula and actual write
## @GenChain: [Allocation and completed energy pass] -> (read mitigation, calculate, open survival, write life) -> [Fixed receipt]
## @GenUnit: Return: Committed recipient loss and adopted sources
## @Invariant: Authority: Health-domain order | LegalPath: Require actual energy before calculating life | Never: Settle a resource or Power domain

static func settle(run: BattleCandidate, damage: DD_HitIdentity, attack: DD_Attack,
		paid: DD_PaidShare) -> DD_ShareResult:
	if paid == null:
		run.failure = "生命裁决缺少已结清精力的伤害份额"
		return null
	var defense := Hook_DamageTaken.mitigation(run, damage, attack, paid.share, paid.debit, paid.energy_after_all)
	var calculated := Resolve_HealthLoss.calculate(run, defense)
	var survival := Hook_DamageTaken.survival(run, damage, paid.share, calculated.pending)
	return Resolve_HealthLoss.write(run, damage, paid.share, paid.debit, calculated, survival)
