class_name Flow_BoundaryFacts
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Execution][Rev: 1] Publish the fact established by a progression boundary
## @GenChain: [Progression fields] -> (freeze one identified fact) -> [Input to the next response stage]
## @GenUnit: Return: Boundary contract and recorded fact
## @Invariant: Authority: Declared boundary facts | LegalPath: Record fields for the named boundary | Never: Run a responding Power while recording

const CONTRACTS := {
	"unit_entered": {
		"event": "unit_entered", "stage": "replacement", "target_field": "entered_unit",
		"fields": ["source", "entered_unit", "displaced_unit", "slot", "replacement_id", "resume_turn_id"],
		"operations": {"restore_health": [], "deal_damage": [], "change_energy": [], "ensure_charge": [], "request_action": [], "change_count": [], "apply_power": []},
		"identities": {"required": ["round", "cycle"]},
	},
	"round_started": {
		"event": "round_started", "stage": "round_preparation", "target_field": "",
		"fields": ["round", "side", "opening"],
		"operations": {"apply_power": [], "change_energy": [], "request_damage": []},
		"identities": {"required": ["round", "cycle"]},
	},
	"cycle_started": {
		"event": "cycle_started", "stage": "cycle_preparation", "target_field": "",
		"fields": ["round", "cycle", "opening"],
		"operations": {"apply_power": [], "change_energy": []},
		"identities": {"required": ["cycle"]},
	},
	"round_ended": {
		"event": "round_ended", "stage": "round_end", "target_field": "",
		"fields": ["round", "side"],
		"operations": {"apply_power": [], "change_energy": [], "request_damage": []},
		"identities": {"required": ["round", "cycle"]},
	},
	"cycle_ended": {
		"event": "cycle_ended", "stage": "cycle_end", "target_field": "",
		"fields": ["round", "cycle"],
		"operations": {"apply_power": [], "change_energy": []},
		"identities": {"required": ["round", "cycle"]},
	},
	"turn_started": {
		"event": "turn_started", "stage": "turn_preparation", "target_field": "actor",
		"fields": ["round", "side", "turn_id", "actor", "turn_kind"],
		"operations": {"restore_health": [], "deal_damage": [], "apply_power": [], "change_energy": [], "request_damage": []},
		"identities": {"required": ["round", "cycle", "turn"]},
	},
	"turn_ended": {
		"event": "turn_ended", "stage": "turn_end", "target_field": "actor",
		"fields": ["round", "side", "turn_id", "actor", "turn_kind", "reason"],
		"operations": {"apply_power": [], "change_energy": [], "request_damage": [], "request_turn": []},
		"identities": {"required": ["round", "cycle", "turn"]},
	},
}

static func publish(run: BattleCandidate, boundary: BD_Boundary) -> PR_PublishedFact:
	run.record(boundary.contract.stage, boundary.contract.event, boundary.fields)
	return Ctx_FactRecorder.publish(run, boundary.contract, boundary.fields)
