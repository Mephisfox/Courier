class_name Flow_HealingFact
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Flow][Rev: 1] Publish a positive recovery with the restored recipient
## @GenChain: [RH_ActualHealing] -> (freeze the actual recovery and current resources) -> [Recorded fact]
## @GenUnit: Return: Optional public recovery fact
## @Invariant: Authority: Healing fact declaration and fields | LegalPath: Publish the completed write | Never: Grant recovery or invoke reactions

static var CONTRACT: Dictionary:
	get:
		return {
			"event": "health_restored", "stage": "health_restored", "delivery_unit": "healing_write", "target_field": "recipient",
			"fields": ["source", "recipient", "actual_healing", "hp_before", "hp", "energy", "charge", "actor", "action_id", "damage_id"],
			"scopes": ["source", "target", "field", "field_and_reserve"],
			"identities": {"required": [], "conditional": ["cycle", "round", "turn", "action", "damage"]},
			"operations": {"deal_damage": OpEffect_DealDamage, "restore_health": OpEffect_RestoreHealth, "change_energy": OpEffect_ChangeEnergy, "apply_power": OpEffect_ApplyPower, "request_action": OpEffect_RequestAction, "request_turn": OpEffect_RequestTurn},
		}


static func publish(run: BattleCandidate, receipt: RH_ActualHealing) -> PR_PublishedFact:
	if receipt.actual <= 0:
		return null
	var fields := {"source": receipt.source, "recipient": receipt.recipient,
		"actual_healing": receipt.actual, "hp_before": receipt.before}
	return Ctx_FactRecorder.publish(run, CONTRACT,
		fields.merged(BattleUnitState.resource_values(run.table.units[receipt.recipient])))
