class_name FlowManager_EnergyChange
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Composition][Rev: 1] Route the energy write to charge, depletion and explicit delivery
## @GenChain: [Payment, effect or damage] -> (energy, charge, optional Power, return) -> [Receipt for the caller or synchronous delivery]
## @GenUnit: Return: EC_ActualChange
## @Invariant: Authority: Order and delivery boundary of a resource change | LegalPath: Route the exact returned write to each consumer | Never: Read balances or calculate credit

static func settle(run: BattleCandidate, source: String, recipient: String,
		amount: int, stage: String) -> EC_ActualChange:
	var energy := ResolveManager_Energy.apply(run, recipient, amount)
	var charge := Resolve_Charge.add(run, recipient, Flow_EnergyConsequences.charge_credit(energy))
	var depletion := Flow_EnergyConsequences.depletion(run, energy)
	if depletion != null:
		ResolveManager_PowerLifecycle.apply(run, recipient, recipient, depletion, stage)
	return EC_ActualChange.new(source, recipient, stage, energy, charge)


static func change(run: BattleCandidate, source: String, recipient: String,
		amount: int, stage: String) -> EC_ActualChange:
	var receipt := settle(run, source, recipient, amount, stage)
	if run.failure.is_empty():
		deliver(run, receipt)
	return receipt


static func deliver(run: BattleCandidate, change_receipt: EC_ActualChange) -> void:
	var fact := publish(run, change_receipt)
	if fact != null:
		FlowManager_PowerResponses.respond(run, fact)


static func publish(run: BattleCandidate, change_receipt: EC_ActualChange, share_id := "") -> PR_PublishedFact:
	return Flow_EnergyConsequences.publish(run, change_receipt, share_id)
