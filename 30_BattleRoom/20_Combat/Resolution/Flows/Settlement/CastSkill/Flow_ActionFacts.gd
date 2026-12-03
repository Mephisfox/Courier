class_name Flow_ActionFacts
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Facts][Rev: 2] Declare and snapshot the beginning and end of a cast
## @GenChain: [Admitted action and paid receipt or completed action] -> (record source, actual writes and causal identity) -> [Published fact]
## @GenUnit: Return: Fact and its own declaration
## @Invariant: Authority: Authored action timings | LegalPath: Capture the active action at this point | Never: Open a Power response while recording

static var STARTED: Dictionary:
	get:
		return {
			"event": "action_started", "stage": "action_start", "target_field": "selected_target",
			"fields": Ctx_ActionInstance.EVENT_FIELDS + ["name"],
			"operations": {"change_energy": OpEffect_ChangeEnergy, "request_action": OpEffect_RequestAction},
			"identities": {"required": ["round", "cycle", "action"], "conditional": ["turn"]},
		}
static var FINISHED: Dictionary:
	get:
		return {
			"event": "action_finished", "stage": "action_finish", "target_field": "selected_target",
			"fields": Ctx_ActionInstance.EVENT_FIELDS,
			"operations": {"restore_health": OpEffect_RestoreHealth, "deal_damage": OpEffect_DealDamage, "change_energy": OpEffect_ChangeEnergy, "request_action": OpEffect_RequestAction},
			"identities": {"required": ["round", "cycle", "action"], "conditional": ["turn"]},
		}


static func started(run: BattleCandidate, payment: Flow_CastPayment, energy: EC_ActualChange) -> PR_PublishedFact:
	var fields := payment.action.event_fields()
	fields.name = payment.skill.display_name
	var actor: Dictionary = run.table.units[payment.action.actor]
	run.record(STARTED.stage, STARTED.event, {"action": fields, "before": payment.before,
		"cost": {"energy": -payment.energy_delta, "charge": -payment.charge_delta, "immediate": payment.skill.immediate},
		"energy_write": energy.fields(), "after": {"energy": actor.energy, "charge": actor.charge}})
	return Ctx_FactRecorder.publish(run, STARTED, fields)


static func finished(run: BattleCandidate, action: Ctx_ActionInstance) -> PR_PublishedFact:
	var fields := action.event_fields()
	run.record(FINISHED.stage, FINISHED.event, fields.merged({"pending_actions": run.execution.pending_actions()}))
	return Ctx_FactRecorder.publish(run, FINISHED, fields)
