class_name FlowManager_RestoreHealth
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Composition][Rev: 1] Route a healing write to adopted action uses and synchronous responses
## @GenChain: [Bound effect] -> (restore, mark uses, publish and settle) -> [Healing receipt]
## @GenUnit: Return: Completed RH_ActualHealing after responses
## @Invariant: Authority: Healing cross-domain order | LegalPath: Use the write receipt for consumption and delivery | Never: Recalculate recovery

static func restore(run: BattleCandidate, source: String, recipient: String,
		power_percent: int, stage: String) -> RH_ActualHealing:
	var receipt := ResolveManager_Healing.apply(run, source, recipient, power_percent)
	Resolve_ConsumePower.mark_action_uses(run, source, receipt.adopted, stage)
	var fact := Flow_HealingFact.publish(run, receipt)
	if fact != null:
		FlowManager_PowerResponses.respond(run, fact)
	return receipt
