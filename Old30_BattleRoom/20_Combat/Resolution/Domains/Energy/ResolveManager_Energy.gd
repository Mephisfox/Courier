class_name ResolveManager_Energy
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Composition][Rev: 1] Connect the recovery opening to the authoritative energy write
## @GenChain: [Energy request] -> (read restrictions, write and return) -> [EC_EnergyWrite]
## @GenUnit: Return: Signed energy receipt
## @Invariant: Authority: Energy domain order | LegalPath: Pass the sampled restrictions directly to the write | Never: Interpret the recipient or charge balance

static func apply(run: BattleCandidate, recipient: String, amount: int) -> EC_EnergyWrite:
	var restrictions := Hook_EnergyRecovery.restrictions(run, recipient, amount)
	return Resolve_WriteEnergy.apply(run, recipient, amount, restrictions)
