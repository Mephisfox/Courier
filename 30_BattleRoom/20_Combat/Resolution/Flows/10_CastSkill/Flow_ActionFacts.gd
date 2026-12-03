class_name Flow_ActionFacts
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Facts][Rev: 2] Declare and snapshot the beginning and end of a cast
## @GenChain: [Admitted action and paid receipt or completed action] -> (record source, actual writes and causal identity) -> [Published fact]
## @GenUnit: Return: Fact and its own declaration
## @Invariant: Authority: Authored action timings | LegalPath: Capture the active action at this point | Never: Open a Power response while recording

const STARTED := {
	"event": "action_started", "stage": "action_start", "target_field": "selected_target",
	"fields": Ctx_ActionInstance.EVENT_FIELDS + ["name"],
	"operations": {"change_energy": [], "ensure_charge": [], "request_action": []},
	"identities": {"required": ["round", "cycle", "action"], "conditional": ["turn"]},
}
const FINISHED := {
	"event": "action_finished", "stage": "action_finish", "target_field": "selected_target",
	"fields": Ctx_ActionInstance.EVENT_FIELDS,
	"operations": {"restore_health": [], "deal_damage": [], "change_energy": [], "ensure_charge": [], "request_action": []},
	"identities": {"required": ["round", "cycle", "action"], "conditional": ["turn"]},
}


static func started(run: BattleCandidate, payment: Flow_CastPayment, energy: EC_ActualChange) -> PR_PublishedFact:
	var fields := payment.action.event_fields()
	fields.name = payment.skill.display_name
	var actor: Dictionary = run.table.units[payment.action.actor]
	run.record(STARTED.stage, STARTED.event, {"action": fields, "before": payment.before,
		"cost": {"energy": -payment.energy_delta, "charge": -payment.charge_delta, "immediate": payment.skill.immediate},
		"cost_contributions": payment.uses, "energy_write": energy.fields(), "after": {"energy": actor.energy, "charge": actor.charge}})
	return Ctx_FactRecorder.publish(run, STARTED, fields)


static func finished(run: BattleCandidate, action: Ctx_ActionInstance) -> PR_PublishedFact:
	var fields := action.event_fields()
	run.record(FINISHED.stage, FINISHED.event, fields.merged({"pending_actions": run.requests.pending_actions()}))
	return Ctx_FactRecorder.publish(run, FINISHED, fields)
