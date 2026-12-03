class_name Flow_BoundaryFacts
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Execution][Rev: 1] Publish the fact established by a progression boundary
## @GenChain: [Progression fields] -> (freeze one identified fact) -> [Input to the next response stage]
## @GenUnit: Return: Boundary contract and recorded fact
## @Invariant: Authority: Declared boundary facts | LegalPath: Record fields for the named boundary | Never: Run a responding Power while recording

static var CONTRACTS: Dictionary:
	get:
		return {
			"unit_entered": {
				"event": "unit_entered", "stage": "replacement", "target_field": "entered_unit",
				"fields": ["source", "entered_unit", "displaced_unit", "slot", "replacement_id", "resume_turn_id"],
				"operations": {"restore_health": OpEffect_RestoreHealth, "deal_damage": OpEffect_DealDamage, "change_energy": OpEffect_ChangeEnergy, "request_action": OpEffect_RequestAction, "apply_power": OpEffect_ApplyPower},
				"identities": {"required": ["round", "cycle"]},
			},
			"round_started": {
				"event": "round_started", "stage": "round_preparation", "target_field": "",
				"fields": ["round", "side", "opening"],
				"operations": {"apply_power": OpEffect_ApplyPower, "change_energy": OpEffect_ChangeEnergy},
				"identities": {"required": ["round", "cycle"]},
			},
			"cycle_started": {
				"event": "cycle_started", "stage": "cycle_preparation", "target_field": "",
				"fields": ["round", "cycle", "opening"],
				"operations": {"apply_power": OpEffect_ApplyPower, "change_energy": OpEffect_ChangeEnergy},
				"identities": {"required": ["cycle"]},
			},
			"round_ended": {
				"event": "round_ended", "stage": "round_end", "target_field": "",
				"fields": ["round", "side"],
				"operations": {"apply_power": OpEffect_ApplyPower, "change_energy": OpEffect_ChangeEnergy},
				"identities": {"required": ["round", "cycle"]},
			},
			"cycle_ended": {
				"event": "cycle_ended", "stage": "cycle_end", "target_field": "",
				"fields": ["round", "cycle"],
				"operations": {"apply_power": OpEffect_ApplyPower, "change_energy": OpEffect_ChangeEnergy},
				"identities": {"required": ["round", "cycle"]},
			},
			"turn_started": {
				"event": "turn_started", "stage": "turn_preparation", "target_field": "actor",
				"fields": ["round", "side", "turn_id", "actor", "turn_kind"],
				"operations": {"restore_health": OpEffect_RestoreHealth, "deal_damage": OpEffect_DealDamage, "apply_power": OpEffect_ApplyPower, "change_energy": OpEffect_ChangeEnergy},
				"identities": {"required": ["round", "cycle", "turn"]},
			},
			"turn_ended": {
				"event": "turn_ended", "stage": "turn_end", "target_field": "actor",
				"fields": ["round", "side", "turn_id", "actor", "turn_kind", "reason"],
				"operations": {"apply_power": OpEffect_ApplyPower, "change_energy": OpEffect_ChangeEnergy, "request_turn": OpEffect_RequestTurn},
				"identities": {"required": ["round", "cycle", "turn"]},
			},
		}

static func publish(run: BattleCandidate, boundary: BD_Boundary) -> PR_PublishedFact:
	run.record(boundary.contract.stage, boundary.contract.event, boundary.fields)
	return Ctx_FactRecorder.publish(run, boundary.contract, boundary.fields)
