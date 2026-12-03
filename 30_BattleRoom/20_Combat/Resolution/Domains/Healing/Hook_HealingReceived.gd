class_name Hook_HealingReceived
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Hook][Rev: 1] Read applicable healing multipliers at the recipient
## @GenChain: [Recipient and current action] -> (read and expand healing contributions) -> [Healing formula]
## @GenUnit: Return: Per-layer contributions
## @Invariant: Authority: Healing received opening | LegalPath: Read at this healing write | Never: Advance Power lifetime

const RECEIVED_PERCENT := "healing_received_percent"
const CONTRIBUTIONS := {RECEIVED_PERCENT: {"type": TYPE_INT, "min": 0, "max": 10000}}


static func multipliers(run: BattleCandidate, recipient: String) -> Array[Dictionary]:
	return Ctx_ReadPowerContributions.by_layer(
		Ctx_ReadPowerContributions.at_opening(run, recipient, run.current_action_id(), RECEIVED_PERCENT))
