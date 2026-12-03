class_name Hook_EnergyRecovery
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Hook][Rev: 1] Read recovery blocks for one proposed increase
## @GenChain: [Recipient and signed request] -> (read active recovery restrictions) -> [Energy write]
## @GenUnit: Return: Applicable Power contributions
## @Invariant: Authority: Energy recovery opening | LegalPath: Sample at the write boundary | Never: Consume uses

const RECOVERY_BLOCKED := "energy_recovery_blocked"
const CONTRIBUTIONS := {RECOVERY_BLOCKED: {"type": TYPE_BOOL}}


static func restrictions(run: BattleCandidate, recipient: String, amount: int) -> Array[Dictionary]:
	if amount <= 0:
		return []
	return Ctx_ReadPowerContributions.at_opening(run, recipient, run.current_action_id(), RECOVERY_BLOCKED)
