class_name Flow_EnergyConsequences
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Flow][Rev: 2] Bind actual energy writes to their consequences and factual delivery
## @GenChain: [Actual energy write] -> (derive charge credit and freeze observed balances) -> [Charge amount and optional fact]
## @GenUnit: Return: Charge credit and optional published fact
## @Invariant: Authority: Energy consequences and factual fields | LegalPath: Use the settled receipt | Never: Open responses or select the next domain

static var CONTRACT: Dictionary:
	get:
		return {
			"event": "energy_changed", "stage": "energy_changed", "delivery_unit": "energy_write", "target_field": "recipient",
			"fields": ["source", "recipient", "actual_energy", "energy_before", "energy", "charge_before", "charge", "actor", "action_id", "damage_id", "share_id"],
			"scopes": ["source", "target", "field", "field_and_reserve"],
			"identities": {"required": [], "conditional": ["cycle", "round", "turn", "action", "damage"]},
			"operations": {"deal_damage": OpEffect_DealDamage, "change_energy": OpEffect_ChangeEnergy, "restore_health": OpEffect_RestoreHealth, "apply_power": OpEffect_ApplyPower, "request_action": OpEffect_RequestAction, "request_turn": OpEffect_RequestTurn},
		}


static func charge_credit(change: EC_EnergyWrite) -> int:
	return absi(change.actual)


static func publish(run: BattleCandidate, change: EC_ActualChange, share_id: String) -> PR_PublishedFact:
	if change.actual == 0:
		return null
	return Ctx_FactRecorder.publish(run, CONTRACT, {"source": change.source,
		"recipient": change.recipient, "actual_energy": change.actual, "energy_before": change.energy_before,
		"energy": change.energy_after, "charge_before": change.charge_before, "charge": change.charge_after,
		"write_stage": change.stage, "share_id": share_id})
