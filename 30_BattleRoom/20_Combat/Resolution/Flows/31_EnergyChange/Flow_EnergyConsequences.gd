class_name Flow_EnergyConsequences
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Flow][Rev: 1] Bind actual energy writes to their consequences and factual delivery
## @GenChain: [Signed write] -> (derive credit, depletion and observed balances) -> [Charge amount, optional Power and fact]
## @GenUnit: Return: Consequence inputs and optional published fact
## @Invariant: Authority: Energy consequences and factual fields | LegalPath: Use the settled receipt and preparation-bound definition | Never: Open responses or select the next domain

const CONTRACT := {
	"event": "energy_changed", "stage": "energy_changed", "delivery_unit": "energy_write", "target_field": "recipient",
	"fields": ["source", "recipient", "actual_energy", "energy_before", "energy", "charge_before", "charge", "actor", "action_id", "damage_id", "share_id"],
	"scopes": ["source", "target", "field", "field_and_reserve"],
	"identities": {"required": [], "conditional": ["cycle", "round", "turn", "action", "damage"]},
	"operations": {"deal_damage": [], "change_energy": [], "refill_energy": [], "restore_health": [], 
		"apply_power": [], "change_count": [], "request_action": [], "request_turn": [], "ensure_charge": []},
}


static func charge_credit(change: EC_EnergyWrite) -> int:
	return absi(change.actual)


static func depletion(run: BattleCandidate, change: EC_EnergyWrite) -> BattlePowerDefinition:
	if change.actual < 0 and change.after == 0:
		return run.catalog.exhaustion
	return null


static func publish(run: BattleCandidate, change: EC_ActualChange, share_id: String) -> PR_PublishedFact:
	if change.actual == 0:
		return null
	return Ctx_FactRecorder.publish(run, CONTRACT, {"source": change.source,
		"recipient": change.recipient, "actual_energy": change.actual, "energy_before": change.energy_before,
		"energy": change.energy_after, "charge_before": change.charge_before, "charge": change.charge_after,
		"write_stage": change.stage, "share_id": share_id})
